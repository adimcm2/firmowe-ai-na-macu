FROM python:3.12-slim
WORKDIR /app
RUN pip install --no-cache-dir "presidio-analyzer==2.2.*" "presidio-anonymizer==2.2.*" flask gunicorn pytest \
 && python -m spacy download pl_core_news_md \
 && python -m spacy download en_core_web_md
COPY serwis.py test_serwis.py ./
EXPOSE 5002
HEALTHCHECK --interval=10s --timeout=5s --start-period=120s --retries=12 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5002/health', timeout=4)"
CMD ["gunicorn", "-w", "1", "--timeout", "60", "-b", "0.0.0.0:5002", "serwis:app"]
