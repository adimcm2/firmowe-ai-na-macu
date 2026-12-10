FROM python:3.12-slim
WORKDIR /app
RUN pip install --no-cache-dir pytest
COPY *.py ./
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
ENTRYPOINT ["python", "/app/start.py"]
CMD ["pomoc"]
