# Production Docker image for free 24/7 hosting (e.g., Hugging Face Spaces Docker SDK - 16 GB RAM Free)
FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    COSMETICXAI_PUBLIC_MODE=1 \
    PORT=7860

RUN apt-get update && apt-get install -y --no-install-recommends \
    libgl1 \
    libglib2.0-0 \
    libxrender1 \
    libxext6 \
    && rm -rf /var/lib/apt/lists/*

# Non-root user (required by Hugging Face Spaces & best practice)
RUN useradd -m -u 1000 appuser
WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

COPY api/ ./api/
COPY src/ ./src/
COPY models/ ./models/
COPY web_dist/ ./web_dist/
COPY data/processed/cosing_dictionary.sqlite ./data/processed/cosing_dictionary.sqlite

RUN chown -R appuser:appuser /app
USER appuser

EXPOSE 7860
CMD ["sh", "-c", "uvicorn api.main:app --host 0.0.0.0 --port ${PORT:-7860}"]
