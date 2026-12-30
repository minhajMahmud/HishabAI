"""Google Drive backup: connection, runs, record checkpoint

Revision ID: 0014
Revises: 0013
Create Date: 2026-12-30
"""
import sqlalchemy as sa
from alembic import op

revision = "0014"
down_revision = "0013"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # New tables only; nothing existing changes.
    op.create_table(
        "backup_connections",
        sa.Column("shop_id", sa.String(36), sa.ForeignKey("shops.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("status", sa.String(12), nullable=False, server_default="disconnected"),
        sa.Column("google_email", sa.String(150), nullable=False, server_default=""),
        sa.Column("refresh_token", sa.Text()),
        sa.Column("access_token", sa.Text()),
        sa.Column("access_expires_at", sa.DateTime(timezone=True)),
        sa.Column("pending_state_hash", sa.String(64), index=True),
        sa.Column("pending_verifier", sa.Text()),
        sa.Column("pending_user_id", sa.String(36)),
        sa.Column("pending_expires_at", sa.DateTime(timezone=True)),
        sa.Column("root_folder_id", sa.String(100), nullable=False, server_default=""),
        sa.Column("shop_folder_id", sa.String(100), nullable=False, server_default=""),
        sa.Column("key_salt", sa.String(64), nullable=False, server_default=""),
        sa.Column("key_check", sa.String(64), nullable=False, server_default=""),
        sa.Column("sealed_key", sa.Text()),
        sa.Column("auto_enabled", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("frequency", sa.String(8), nullable=False, server_default="daily"),
        sa.Column("last_success_at", sa.DateTime(timezone=True)),
        sa.Column("next_due_at", sa.DateTime(timezone=True)),
        sa.Column("last_error", sa.String(255), nullable=False, server_default=""),
        sa.Column("connected_by", sa.String(36)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_table(
        "backup_runs",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("shop_id", sa.String(36), sa.ForeignKey("shops.id", ondelete="CASCADE"), nullable=False),
        sa.Column("kind", sa.String(12), nullable=False, server_default="full"),
        sa.Column("trigger", sa.String(12), nullable=False, server_default="manual"),
        sa.Column("status", sa.String(10), nullable=False, server_default="queued"),
        sa.Column("stage", sa.String(12), nullable=False, server_default="preparing"),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("error", sa.String(255), nullable=False, server_default=""),
        sa.Column("base_backup_id", sa.String(36)),
        sa.Column("record_counts", sa.JSON(), nullable=False, server_default="{}"),
        sa.Column("size_bytes", sa.BigInteger(), nullable=False, server_default="0"),
        sa.Column("sha256", sa.String(64), nullable=False, server_default=""),
        sa.Column("drive_file_id", sa.String(100), nullable=False, server_default=""),
        sa.Column("drive_meta_id", sa.String(100), nullable=False, server_default=""),
        sa.Column("schema_version", sa.String(20), nullable=False, server_default=""),
        sa.Column("created_by", sa.String(36)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True)),
        sa.Column("finished_at", sa.DateTime(timezone=True)),
    )
    op.create_index("ix_backup_runs_shop", "backup_runs", ["shop_id", "created_at"])
    op.create_table(
        "backup_record_states",
        sa.Column("shop_id", sa.String(36), sa.ForeignKey("shops.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("table_name", sa.String(40), primary_key=True),
        sa.Column("record_id", sa.String(80), primary_key=True),
        sa.Column("digest", sa.String(64), nullable=False),
    )


def downgrade() -> None:
    op.drop_table("backup_record_states")
    op.drop_index("ix_backup_runs_shop", table_name="backup_runs")
    op.drop_table("backup_runs")
    op.drop_table("backup_connections")
