import json
import logging
from urllib.parse import unquote_plus

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event, context):
    """Log each uploaded asset while leaving processing extensible."""
    for record in event.get("Records", []):
        encoded_key = record.get("s3", {}).get("object", {}).get("key", "unknown")
        object_key = unquote_plus(encoded_key)
        logger.info("Image received: %s", object_key)

    return {"statusCode": 200, "body": json.dumps({"processed": True})}
