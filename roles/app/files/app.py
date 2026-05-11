"""Minimal Flask API used by the TP DevOps S8 deployment."""

import os

import psycopg2
from flask import Flask, jsonify, request

app = Flask(__name__)


def get_conn():
    return psycopg2.connect(
        host=os.environ.get("DB_HOST", "127.0.0.1"),
        port=int(os.environ.get("DB_PORT", "5432")),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
    )


def init_schema():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "CREATE TABLE IF NOT EXISTS items ("
                "id SERIAL PRIMARY KEY, "
                "name TEXT NOT NULL, "
                "created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)"
            )


@app.route("/health")
def health():
    try:
        with get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1")
                cur.fetchone()
        return jsonify(status="ok", db="up"), 200
    except Exception as exc:  # noqa: BLE001
        return jsonify(status="degraded", db=str(exc)), 503


@app.route("/items", methods=["GET", "POST"])
def items():
    if request.method == "POST":
        payload = request.get_json(force=True, silent=True) or {}
        name = payload.get("name", "")
        with get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "INSERT INTO items (name) VALUES (%s) RETURNING id",
                    (name,),
                )
                new_id = cur.fetchone()[0]
        return jsonify(id=new_id, name=name), 201

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT id, name FROM items ORDER BY id")
            rows = cur.fetchall()
    return jsonify([{"id": row[0], "name": row[1]} for row in rows])


@app.route("/")
def index():
    return jsonify(
        app="efrei-devops-tp2",
        env=os.environ.get("APP_ENV", "dev"),
        version="1.0.0",
    )


if __name__ == "__main__":
    init_schema()
    app.run(
        host=os.environ.get("APP_HOST", "127.0.0.1"),
        port=int(os.environ.get("APP_PORT", "8000")),
    )
