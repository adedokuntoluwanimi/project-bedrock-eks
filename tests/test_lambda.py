import importlib.util
import logging
from pathlib import Path
import unittest


HANDLER_PATH = Path(__file__).parents[1] / "lambda" / "handler.py"
SPEC = importlib.util.spec_from_file_location("asset_handler", HANDLER_PATH)
asset_handler = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(asset_handler)


class AssetProcessorTests(unittest.TestCase):
    def test_logs_decoded_object_name(self):
        event = {
            "Records": [
                {"s3": {"object": {"key": "products%2Fsummer+hat.jpg"}}}
            ]
        }

        with self.assertLogs(asset_handler.logger, logging.INFO) as captured:
            response = asset_handler.lambda_handler(event, None)

        self.assertEqual(200, response["statusCode"])
        self.assertIn("Image received: products/summer hat.jpg", captured.output[0])

    def test_handles_event_without_records(self):
        response = asset_handler.lambda_handler({}, None)
        self.assertEqual(200, response["statusCode"])


if __name__ == "__main__":
    unittest.main()

