FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PYTHONIOENCODING=utf-8 \
    FASTEMBED_CACHE=/modelos \
    EMBEDDINGS_MODEL=sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2

WORKDIR /app
COPY requirements.txt constraints.txt ./
# constraints.txt fija las versiones ya probadas: el servidor instala exactamente las mismas
RUN pip install --no-cache-dir -r requirements.txt -c constraints.txt
# El modelo de embeddings queda dentro de la imagen: el contenedor no descarga nada al arrancar.
# Se toma de paquete/modelos.tar si existe (en la red universitaria la descarga falla a veces); si no, se baja de Hugging Face.
RUN --mount=type=bind,source=paquete,target=/paquete set -e; if [ -f /paquete/modelos.tar ]; then tar xf /paquete/modelos.tar -C /; fi; python -c "import os; from fastembed import TextEmbedding; TextEmbedding(os.environ['EMBEDDINGS_MODEL'], cache_dir=os.environ['FASTEMBED_CACHE'])"

# solo lo que usa la app (sin pruebas ni el paquete del modelo)
COPY app.py ./
COPY core ./core
COPY ia ./ia
COPY plantillas ./plantillas
COPY static ./static
EXPOSE 8770
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8770"]
