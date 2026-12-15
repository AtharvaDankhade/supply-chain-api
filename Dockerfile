FROM python:3.13-slim AS builder
WORKDIR /build
COPY app.py .
RUN python3 -m py_compile app.py

FROM gcr.io/distroless/python3-debian13:nonroot
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY --from=builder --chown=65532:65532 /build/app.py .
EXPOSE 8085
CMD ["app.py"]
