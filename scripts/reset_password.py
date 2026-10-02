"""Reset de password para dimcairion@live.com -> test123 (ejecuta el agente).

Conecta directo al postgres publicado de la notebook (192.0.2.20:5432),
genera el hash bcrypt in-process y escribe con query parametrizada.
Se corre con: /tmp/bcrypttest/bin/python <este archivo>
"""
import asyncio
import bcrypt
import asyncpg
from pathlib import Path

ENV = Path("/workspace/desarrollosPersonales/ProyectoMagicTCG/infra/.env")


def env(k: str, default: str | None = None) -> str:
    for line in ENV.read_text().splitlines():
        if line.startswith(f"{k}="):
            return line.split("=", 1)[1].strip()
    if default is not None:
        return default
    raise KeyError(k)


async def main() -> None:
    user = env("POSTGRES_USER", "mtcg")
    password = env("POSTGRES_PASSWORD", "__REDACTADO_CLAVE_EN_DATABASE_URL__")
    db = env("POSTGRES_DB", "mtcg")

    conn = await asyncpg.connect(
        host="192.0.2.20", port=5432, user=user, password=password, database=db
    )

    before = await conn.fetchrow(
        "SELECT left(password_hash, 10) AS h, is_active FROM auth_user WHERE email=$1",
        "dimcairion@live.com",
    )
    if before is None:
        print("ERROR: el usuario no existe en esta DB")
        return
    print(f"antes:   hash={before['h']!r} is_active={before['is_active']}")

    new_hash = bcrypt.hashpw(b"test123", bcrypt.gensalt(rounds=12)).decode()

    status = await conn.execute(
        "UPDATE auth_user SET password_hash=$1, updated_at=now() WHERE email=$2",
        new_hash,
        "dimcairion@live.com",
    )
    print(f"update:  {status}")

    after = await conn.fetchrow(
        "SELECT left(password_hash, 7) AS prefix, length(password_hash) AS len "
        "FROM auth_user WHERE email=$1",
        "dimcairion@live.com",
    )
    print(f"despues: prefix={after['prefix']!r} len={after['len']} (esperado '$2b$12' y 60)")

    stored = await conn.fetchval(
        "SELECT password_hash FROM auth_user WHERE email=$1", "dimcairion@live.com"
    )
    print(f"checkpw(test123): {bcrypt.checkpw(b'test123', stored.encode())}")

    await conn.close()


asyncio.run(main())
