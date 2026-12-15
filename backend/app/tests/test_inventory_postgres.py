"""What SQLite cannot show: row locks under real concurrency, the append-only trigger and migration 0007 on data.

Needs an empty, disposable database (its public schema is dropped):
    TEST_POSTGRES_URL=postgresql+psycopg://user:password@host/throwaway pytest app/tests/test_inventory_postgres.py
"""
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import sessionmaker

from app.config.settings import get_settings
from app.database.session import get_db
from app.tests.conftest import API, SHOP, auth, register, uid
from app.tests.test_bookkeeping import make_product, sale
from app.tests.test_inventory import counted, decide, levels, move, start, submit

URL = os.environ.get("TEST_POSTGRES_URL")
pytestmark = pytest.mark.skipif(not URL, reason="TEST_POSTGRES_URL is not set")


@pytest.fixture
def alembic(monkeypatch):
    monkeypatch.setenv("DATABASE_URL", URL)
    get_settings.cache_clear()
    engine = create_engine(URL)
    with engine.begin() as db:
        db.execute(text("DROP SCHEMA public CASCADE"))
        db.execute(text("CREATE SCHEMA public"))
    engine.dispose()
    yield Config(str(Path(__file__).resolve().parents[2] / "alembic.ini"))
    get_settings.cache_clear()


@pytest.fixture
def engine(alembic):
    command.upgrade(alembic, "head")
    engine = create_engine(URL, pool_size=20)
    yield engine
    engine.dispose()


@pytest.fixture
def client(engine):
    from app.main import create_app

    app = create_app()
    factory = sessionmaker(engine, expire_on_commit=False)

    def _db():
        with factory() as session:
            yield session

    app.dependency_overrides[get_db] = _db
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def merchant(client):
    headers = auth(register(client))
    assert client.post(f"{API}/shop", json=SHOP, headers=headers).status_code == 201
    return headers


def together(*calls):
    with ThreadPoolExecutor(len(calls)) as pool:
        return sorted(f.result().status_code for f in [pool.submit(c) for c in calls])


def test_concurrent_sales_never_oversell(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    codes = together(*[lambda: sale(client, merchant, p, 7, 6000, 42000)] * 8)
    assert codes == [201] + [409] * 7
    assert levels(client, merchant, p)[0] == 3


def test_concurrent_retries_and_moves_apply_once(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    key = uid()
    assert together(*[lambda: move(client, merchant, p, 4, move_id=key)] * 6) == [200] * 5 + [201]
    assert levels(client, merchant, p) == (6, 4, 0)
    # A sale and a damage report race for the same last units.
    assert together(lambda: sale(client, merchant, p, 6, 6000, 36000), lambda: move(client, merchant, p, 6)) == [201, 409]
    assert levels(client, merchant, p)[0] == 0


def test_concurrent_counts_and_approvals(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    assert together(*[lambda: start(client, merchant)] * 5) == [201] + [409] * 4
    count = client.get(f"{API}/stock-counts", headers=merchant).json()[0]["id"]
    counted(client, merchant, count, **{p: 7})
    submit(client, merchant, count)
    assert together(*[lambda: decide(client, merchant, count, "approve")] * 5) == [200] * 5
    assert levels(client, merchant, p)[0] == 7


def test_ledger_rows_cannot_be_changed_or_deleted(client, merchant, engine):
    make_product(client, merchant, stock=10)
    for statement in ("UPDATE inventory_movements SET quantity_change = 99", "DELETE FROM inventory_movements"):
        with pytest.raises(DBAPIError, match="append-only"), engine.begin() as db:
            db.execute(text(statement))


def test_migration_keeps_every_stock_total_and_matches_the_models(alembic):
    command.upgrade(alembic, "0006")
    engine = create_engine(URL)
    totals = text("SELECT product_id, sum(quantity_change) FROM inventory_movements GROUP BY product_id ORDER BY 1")
    with engine.begin() as db:
        db.execute(text("INSERT INTO users (id, full_name, mobile, password_hash, is_active, created_at) "
                        "VALUES ('u', 'Rahim', '01712345678', 'x', true, now())"))
        db.execute(text("INSERT INTO shops (id, owner_user_id, shop_name, owner_name, mobile, address, business_type, "
                        "opening_time, closing_time, currency, opening_cash_paisa, created_at, updated_at) VALUES "
                        "('s', 'u', 'S', 'R', '01712345678', 'A', 'grocery', '08:00', '22:00', 'BDT', 0, now(), now())"))
        for pid, changes in {"a": (100, -20, -3.5), "b": (7.25,)}.items():
            db.execute(text("INSERT INTO products (id, shop_id, name, name_key, category, unit, purchase_price_paisa, "
                            "selling_price_paisa, minimum_stock, active, created_at, updated_at) VALUES "
                            "(:p, 's', :p, :p, 'g', 'kg', 1, 2, 0, true, now(), now())"), {"p": pid})
            for i, change in enumerate(changes):
                db.execute(text("INSERT INTO inventory_movements (id, shop_id, product_id, quantity_change, kind, reason, "
                                "note, occurred_at, created_by, created_at) VALUES "
                                "(:i, 's', :p, :q, 'adjustment', 'r', '', now(), 'u', now())"),
                           {"i": f"{pid}{i}", "p": pid, "q": change})
        before = db.execute(totals).all()
    command.upgrade(alembic, "head")
    command.check(alembic)  # Fails if the migrations and the models describe different tables.
    with engine.begin() as db:
        assert db.execute(totals).all() == before
        assert db.scalar(text("SELECT count(*) FROM inventory_movements WHERE state <> 'sellable'")) == 0
    command.downgrade(alembic, "0006")
    with engine.begin() as db:
        assert db.execute(totals).all() == before
    engine.dispose()
