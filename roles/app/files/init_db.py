"""One-shot DB schema initializer used by the app role."""

from app import init_schema

if __name__ == "__main__":
    init_schema()
    print("schema ready")
