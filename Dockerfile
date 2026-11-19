FROM python:3.12-slim

RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app
COPY global-bundle.pem /app/global-bundle.pem
COPY requirements.txt ./

RUN pip install --no-cache-dir --only-binary=:all: --require-hashes -r requirements.txt

COPY manage.py ./
COPY todoApp/ ./todoApp/
COPY todos/ ./todos/
COPY staticfiles/ ./staticfiles/

EXPOSE 8000

CMD ["sh", "-c", "python manage.py migrate --noinput && python manage.py runserver 0.0.0.0:8000"]
