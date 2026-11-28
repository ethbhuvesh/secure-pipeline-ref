"""Minimal Flask service used as the payload for the reference secure pipeline.

Run locally with:  flask --app app run
Production entrypoint (container): gunicorn app:app
"""

from flask import Flask

APP_VERSION = "2.0.0"

app = Flask(__name__)


@app.route("/")
def home():
    return "Hello from the reference secure pipeline!"


@app.route("/health")
def health():
    return {"status": "ok"}


@app.route("/version")
def version():
    return {"version": APP_VERSION}
