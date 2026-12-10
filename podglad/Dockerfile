FROM python:3.12-slim
WORKDIR /app
COPY serwer.py .
# Shared volume with the gateway (non-root uid 65532 in the LiteLLM image): both write their last request there.
RUN mkdir /wspolne && chown 65532:65532 /wspolne
USER 65532
ENV PYTHONUNBUFFERED=1
EXPOSE 8098
HEALTHCHECK --interval=10s --timeout=3s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8098/v1/models', timeout=2)"
CMD ["python", "serwer.py"]
