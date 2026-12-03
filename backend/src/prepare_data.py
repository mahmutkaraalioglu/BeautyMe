from pathlib import Path
import numpy as np
import pandas as pd
from rdkit import Chem, RDLogger
from rdkit.Chem import Descriptors, rdFingerprintGenerator
from rdkit.Chem.MolStandardize import rdMolStandardize

# Gereksiz RDKit teknik uyarılarını gizle
RDLogger.DisableLog('rdApp.*')

BACKEND_DIR = Path(__file__).resolve().parent.parent
RAW_DATA_PATH = BACKEND_DIR / 'data' / 'raw' / 'tox21.csv'
PROCESSED_DIR = BACKEND_DIR / 'data' / 'processed'

TARGET_COLS = [
    'NR-AR', 'NR-AR-LBD', 'NR-AhR', 'NR-Aromatase', 'NR-ER', 'NR-ER-LBD',
    'NR-PPAR-gamma', 'SR-ARE', 'SR-ATAD5', 'SR-HSE', 'SR-MMP', 'SR-p53'
]

def standardize_smiles(smiles: str):
    """SMILES doğrular, tuz/çözücü kalıntılarını temizler ve kanonik SMILES döndürür."""
    if not isinstance(smiles, str) or not smiles.strip():
        return None
    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        return None

    # En büyük organik parçayı seç (sodyum, klorür, su vb. tuzları temizler)
    chooser = rdMolStandardize.LargestFragmentChooser()
    mol = chooser.choose(mol)

    # Standart (Kanonik) SMILES üret
    return Chem.ToSmiles(mol, canonical=True, isomericSmiles=False) if hasattr(Chem, 'ToSmiles') else Chem.MolToSmiles(mol, canonical=True, isomericSmiles=False)

def extract_features(smiles_list, radius=2, n_bits=2048):
    """2048 bitlik Morgan Fingerprints + 6 Fizikokimyasal RDKit tanımlayıcısını çıkarır."""
    features = []
    valid_indices = []
    
    # RDKit Morgan Fingerprint üreteci
    mfpgen = rdFingerprintGenerator.GetMorganGenerator(radius=radius, fpSize=n_bits)

    for idx, smi in enumerate(smiles_list):
        mol = Chem.MolFromSmiles(smi)
        if mol is None:
            continue

        # 1. Kimyasal alt yapı parmak izi (2048 bit)
        fp_arr = mfpgen.GetFingerprintAsNumPy(mol).astype(np.float32)

        # 2. Fizikokimyasal özellikler (Cilt emilimi ve toksisite göstergeleri)
        desc_arr = np.array([
            Descriptors.MolWt(mol),             # Molekül Ağırlığı
            Descriptors.MolLogP(mol),           # Yağda çözünürlük (Lipofiliklik)
            Descriptors.TPSA(mol),              # Kutupsal Yüzey Alanı
            Descriptors.NumHDonors(mol),        # Hidrojen Bağı Verici Sayısı
            Descriptors.NumHAcceptors(mol),     # Hidrojen Bağı Alıcı Sayısı
            Descriptors.NumRotatableBonds(mol)  # Dönebilir Bağ Sayısı
        ], dtype=np.float32)

        features.append(np.concatenate([fp_arr, desc_arr]))
        valid_indices.append(idx)

    fp_cols = [f'fp_{i}' for i in range(n_bits)]
    desc_cols = ['MolWt', 'MolLogP', 'TPSA', 'NumHDonors', 'NumHAcceptors', 'NumRotatableBonds']

    X = pd.DataFrame(features, columns=fp_cols + desc_cols)
    return X, valid_indices

def aggregate_targets_with_conflict_removal(df: pd.DataFrame, target_cols: list[str]):
    """Aynı kanonik SMILES için çakışan (0 vs 1) etiketleri NaN yapar ve loglar."""
    grouped = df.groupby('clean_smiles')[target_cols]
    t_min = grouped.min()
    t_max = grouped.max()

    conflicts = t_min.notna() & (t_min != t_max)
    conflict_counts = conflicts.sum().to_dict()
    total_conflicts = int(conflicts.values.sum())

    df_clean = t_max.mask(conflicts, np.nan).reset_index()
    # Tüm hedefleri NaN kalan satırları çıkar
    all_nan_mask = df_clean[target_cols].isna().all(axis=1)
    dropped_all_nan = int(all_nan_mask.sum())
    if dropped_all_nan > 0:
        df_clean = df_clean.loc[~all_nan_mask].reset_index(drop=True)

    return df_clean, conflict_counts, total_conflicts, dropped_all_nan


if __name__ == "__main__":
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    targets_out = PROCESSED_DIR / 'tox21_clean_targets.csv'
    features_out = PROCESSED_DIR / 'tox21_features.parquet'

    print(f"1/4 - {RAW_DATA_PATH} okunuyor...")
    df = pd.read_csv(RAW_DATA_PATH)
    print(f"      Ham kayıt sayısı: {len(df)}")

    print("2/4 - Kimyasal yapılar (SMILES) temizleniyor ve standartlaştırılıyor (15-20 sn sürebilir)...")
    df['clean_smiles'] = df['smiles'].apply(standardize_smiles)
    df = df.dropna(subset=['clean_smiles']).reset_index(drop=True)

    # Tuz temizliği sonrası aynı moleküle dönüşen kayıtları birleştir, çakışan etiketleri çıkar
    df_clean, conflict_counts, total_conflicts, dropped_all_nan = aggregate_targets_with_conflict_removal(
        df, TARGET_COLS
    )
    print(f"      Temizlenmiş benzersiz molekül sayısı: {len(df_clean)}")
    print(f"      Çakışan (0 vs 1) etiket sayısı (çıkarılan): {total_conflicts} { {k: int(v) for k, v in conflict_counts.items() if v > 0} }")
    if dropped_all_nan > 0:
        print(f"      Tüm hedefleri boş kalan çıkarılan molekül sayısı: {dropped_all_nan}")

    print("3/4 - Kimyasal özellikler (Morgan Fingerprints + Descriptors) çıkarılıyor...")
    X, valid_idx = extract_features(df_clean['clean_smiles'])
    df_clean = df_clean.iloc[valid_idx].reset_index(drop=True)
    print(f"      Özellik matrisi boyutu: {X.shape}")

    print("4/4 - Temiz veri dosyaları diske kaydediliyor...")
    df_clean.to_csv(targets_out, index=False)
    X.to_parquet(features_out, index=False)
    print(f"TAMAMLANDI! '{targets_out}' ve '{features_out}' oluşturuldu.")