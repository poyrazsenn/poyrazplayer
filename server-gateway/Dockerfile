FROM python:3.12-slim
RUN pip install --no-cache-dir "httpx[http2]==0.27.*" "pyjwt[crypto]==2.*" \
 && useradd -r -u 10001 gateway && mkdir -p /data && chown gateway /data
WORKDIR /app
COPY gateway.py .
USER gateway
ENV PYTHONUNBUFFERED=1
EXPOSE 8080
HEALTHCHECK --interval=60s --timeout=5s CMD python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:8080/v1/health')"
CMD ["python", "gateway.py"]
