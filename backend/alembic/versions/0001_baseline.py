"""Baseline schema snapshot for Digital Society (Griha) v2.4.

Revision ID: 0001_baseline
Revises:
Create Date: 2026-12-22
"""

revision = "0001_baseline"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Baseline corresponds to tables initialized by main.init_db().
    pass


def downgrade() -> None:
    pass
