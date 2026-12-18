FROM python:3.12-slim
RUN pip install --no-cache-dir "httpx[http2]==0.27.*" "pyjwt[crypto]==2.*"
WORKDIR /app
COPY push.py .
ENV PYTHONUNBUFFERED=1
CMD ["python", "push.py"]
