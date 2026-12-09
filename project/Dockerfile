FROM python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    MODEL_DIR=/opt/model

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RRUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libzstd1=1.5.7+dfsg-1+deb13u1 \
        libc-bin=2.41-12+deb13u6 \
        libc6=2.41-12+deb13u6 \
        libssl3t64=3.5.10-1~deb13u1 \
        openssl=3.5.10-1~deb13u1 \
        openssl-provider-legacy=3.5.10-1~deb13u1 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt requirements-model.txt ./

RUN pip install --no-cache-dir \
    -r requirements.txt \
    -r requirements-model.txt

RUN python -m pip uninstall -y setuptools \
    && python -m pip check

ARG MODEL_URL=https://huggingface.co/distilbert/distilbert-base-uncased-finetuned-sst-2-english/resolve/4643665f84c6760e3cbf6adaace6c398592270af/onnx

RUN mkdir -p /opt/model \
    && python -c "import sys; from urllib.request import urlretrieve; [urlretrieve(sys.argv[1] + '/' + f, '/opt/model/' + f) for f in ('model.onnx', 'tokenizer.json')]" "$MODEL_URL" \
    && echo "252cf7048af94a1599019fef35961b2bd3d6db13df0b0a4b032b92baeae31939  /opt/model/model.onnx" | sha256sum -c -

RUN useradd --create-home --uid 10001 appuser

COPY main.py .

USER appuser

EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
