from typing import Protocol


class Ctx(Protocol):
    """What services need from the caller: the authorized shop and acting user (api.deps.ShopContext)."""

    @property
    def shop_id(self) -> str: ...

    @property
    def user_id(self) -> str: ...
