from sqlalchemy.orm import Session

from app.models import AuditLog


def audit(db: Session, *, shop_id: str | None, user_id: str | None, action: str, entity_type: str,
          entity_id: str | None, **details: object) -> None:
    db.add(AuditLog(shop_id=shop_id, user_id=user_id, action=action, entity_type=entity_type,
                    entity_id=entity_id, details={k: v for k, v in details.items() if v is not None}))
