"""
Configuration module for SearchIQS Ashford Land Records Scraper.
Handles environment variables, default settings, proxy configuration,
dynamic date calculation, and Google Sheets integration parameters.
"""

import os
from datetime import datetime, timedelta
from pathlib import Path
from dotenv import load_dotenv

# Load environment variables from .env file if available
BASE_DIR = Path(__file__).resolve().parent
ENV_PATH = BASE_DIR / ".env"
if ENV_PATH.exists():
    load_dotenv(dotenv_path=ENV_PATH)
else:
    load_dotenv()


# Target SearchIQS Portal Endpoints
BASE_URL = os.getenv("BASE_URL", "https://www.searchiqs.com/CTASH/")
PORTAL_NAME = "Ashford, CT Land Records"

# Dynamic Date Configuration (Calculated dynamically at runtime)
def get_date_range(days_back: int = 80):
    """
    Returns (from_date_str, to_date_str) formatted as MM/DD/YYYY.
    - To Date: Current date at runtime.
    - From Date: Exactly `days_back` days prior to current date.
    Never hardcoded.
    """
    to_date = datetime.now()
    from_date = to_date - timedelta(days=days_back)
    return from_date.strftime("%m/%d/%Y"), to_date.strftime("%m/%d/%Y")


# Default Target Fields (Required 8 columns)
RECORD_FIELDS = [
    "Party 1",
    "Party 2",
    "Type",
    "Book-Page",
    "Date",
    "Description",
    "Additional Description",
    "Related",
]

# HTTP Session & Request Settings
DEFAULT_HEADERS = {
    "User-Agent": os.getenv(
        "USER_AGENT",
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
    ),
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7",
    "Accept-Language": "en-US,en;q=0.9",
    "Accept-Encoding": "gzip, deflate, br",
    "Connection": "keep-alive",
    "Upgrade-Insecure-Requests": "1",
    "Sec-Ch-Ua": '"Chromium";v="124", "Google Chrome";v="124", "Not-A.Brand";v="99"',
    "Sec-Ch-Ua-Mobile": "?0",
    "Sec-Ch-Ua-Platform": '"Windows"',
    "Sec-Fetch-Dest": "document",
    "Sec-Fetch-Mode": "navigate",
    "Sec-Fetch-Site": "same-origin",
    "Sec-Fetch-User": "?1",
}

# Proxy Settings
# Can be configured via environment variable HTTP_PROXY / HTTPS_PROXY / PROXY_URL or CLI flag
PROXY_URL = os.getenv("PROXY_URL", os.getenv("HTTPS_PROXY", os.getenv("HTTP_PROXY", None)))

# Rate Limiting & Retry Controls
REQUEST_DELAY_SECONDS = float(os.getenv("REQUEST_DELAY_SECONDS", "1.5"))
MAX_RETRIES = int(os.getenv("MAX_RETRIES", "3"))
RETRY_BACKOFF_FACTOR = float(os.getenv("RETRY_BACKOFF_FACTOR", "2.0"))
REQUEST_TIMEOUT = int(os.getenv("REQUEST_TIMEOUT", "30"))

# Google Sheets Configuration
GOOGLE_SERVICE_ACCOUNT_FILE = os.getenv(
    "GOOGLE_SERVICE_ACCOUNT_FILE", str(BASE_DIR / "credentials.json")
)
GOOGLE_SHEET_ID = os.getenv("GOOGLE_SHEET_ID", "")
GOOGLE_SHEET_NAME = os.getenv("GOOGLE_SHEET_NAME", "Ashford CT Land Records")
GOOGLE_WORKSHEET_TITLE = os.getenv("GOOGLE_WORKSHEET_TITLE", "Records")

# Local File Export Backup
OUTPUT_CSV_FILE = os.getenv("OUTPUT_CSV_FILE", str(BASE_DIR / "ashford_land_records.csv"))
OUTPUT_JSON_FILE = os.getenv("OUTPUT_JSON_FILE", str(BASE_DIR / "ashford_land_records.json"))
