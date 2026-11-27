FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update \
    && apt-get upgrade -y \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt ./

RUN pip install --no-cache-dir --only-binary=:all: --require-hashes -r requirements.txt

COPY global-bundle.pem /app/global-bundle.pem

COPY manage.py ./
COPY todoApp/ ./todoApp/
COPY todos/ ./todos/
COPY staticfiles/ ./staticfiles/

# Collect Django static files during image build
RUN DJANGO_SECRET_KEY="temporary-build-only-key" \
    DB_ENGINE=sqlite \
    python manage.py collectstatic --noinput

# Create non-root application user
RUN useradd --create-home --shell /usr/sbin/nologin appuser \
    && chown -R appuser:appuser /app

USER appuser

EXPOSE 8000

CMD ["gunicorn", "todoApp.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "3", "--access-logfile", "-", "--error-logfile", "-"]
