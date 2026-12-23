FROM python:3.11-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PIP_NO_CACHE_DIR=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
    && groupadd --gid 10001 dnz \
    && useradd --uid 10001 --gid 10001 --create-home dnz \
    && mkdir -p /data && chown 10001:10001 /data
COPY paper_engine.py analysis_modules.py forward_paper.py forward_dashboard.py compare_strategies.py paper_app.py ./
USER 10001:10001
CMD ["python","forward_paper.py","--strategy","consensus12","--db","/data/consensus12.sqlite3"]
