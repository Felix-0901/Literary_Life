from app.schemas.common import ApiModel


class QuoteResponse(ApiModel):
    id: int
    content: str
    author: str
    source: str
    category: str
    is_favorite: bool = False
