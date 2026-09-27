#!/usr/bin/env python3
"""
Main Execution Script for SearchIQS Ashford, CT Land Records Scraper.

Usage:
    python main.py
    python main.py --proxy "http://username:password@proxyserver.com:8080"
    python main.py --sheet-id "YOUR_GOOGLE_SHEET_ID" --credentials "path/to/credentials.json"
    python main.py --days 80
"""

import sys
import time
import argparse
import logging
from pathlib import Path
from datetime import datetime

import config
from scraper import SearchIQSScraper
from sheets_exporter import GoogleSheetsExporter


def setup_logging(verbose: bool = False):
    """Configures structured console and file logging."""
    log_level = logging.DEBUG if verbose else logging.INFO
    formatter = logging.Formatter(
        "[%(asctime)s] [%(levelname)s] [%(name)s]: %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )

    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(log_level)
    console_handler.setFormatter(formatter)

    file_handler = logging.FileHandler("scraper.log", mode="a", encoding="utf-8")
    file_handler.setLevel(logging.DEBUG)
    file_handler.setFormatter(formatter)

    root_logger = logging.getLogger()
    root_logger.setLevel(logging.DEBUG)
    root_logger.handlers = [console_handler, file_handler]


def parse_arguments() -> argparse.Namespace:
    """Parses command line arguments."""
    parser = argparse.ArgumentParser(
        description="SearchIQS Ashford, CT Land Records Web Scraper & Google Sheets Sync",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    parser.add_argument(
        "--proxy",
        type=str,
        default=config.PROXY_URL,
        help="HTTP/HTTPS/SOCKS proxy URL (e.g., http://proxy.example.com:8080)",
    )
    parser.add_argument(
        "--days",
        type=int,
        default=80,
        help="Number of days prior to today for search window (default: 80 days)",
    )
    parser.add_argument(
        "--credentials",
        type=str,
        default=config.GOOGLE_SERVICE_ACCOUNT_FILE,
        help="Path to Google Service Account credentials.json file",
    )
    parser.add_argument(
        "--sheet-id",
        type=str,
        default=config.GOOGLE_SHEET_ID,
        help="Google Sheet Spreadsheet ID (from URL)",
    )
    parser.add_argument(
        "--sheet-name",
        type=str,
        default=config.GOOGLE_SHEET_NAME,
        help="Google Sheet document title if creating a new one",
    )
    parser.add_argument(
        "--worksheet",
        type=str,
        default=config.GOOGLE_WORKSHEET_TITLE,
        help="Worksheet / tab name inside the spreadsheet",
    )
    parser.add_argument(
        "--output-csv",
        type=str,
        default=config.OUTPUT_CSV_FILE,
        help="Path for local CSV export backup",
    )
    parser.add_argument(
        "--output-json",
        type=str,
        default=config.OUTPUT_JSON_FILE,
        help="Path for local JSON export backup",
    )
    parser.add_argument(
        "--no-sheets",
        action="store_true",
        help="Skip Google Sheets upload (local file export only)",
    )
    parser.add_argument(
        "--verbose", "-v",
        action="store_true",
        help="Enable verbose debug logging",
    )

    return parser.parse_args()


def main():
    """Main pipeline execution."""
    args = parse_arguments()
    setup_logging(args.verbose)
    logger = logging.getLogger("main")

    start_time = time.time()
    from_date, to_date = config.get_date_range(args.days)

    print("=" * 80)
    print("  SEARCHIQS ASHFORD, CT LAND RECORDS AUTOMATED SCRAPER")
    print("=" * 80)
    print(f"[*] Portal Target     : {config.BASE_URL}")
    print(f"[*] Dynamic Date Range: {from_date} to {to_date} (Past {args.days} days)")
    print(f"[*] Target Fields (8) : {', '.join(config.RECORD_FIELDS)}")
    if args.proxy:
        print(f"[*] Proxy Configured  : {args.proxy}")
    print("=" * 80)

    # 1. Initialize Scraper Engine
    scraper = SearchIQSScraper(
        base_url=config.BASE_URL,
        proxy=args.proxy,
        days_back=args.days,
    )

    # 2. Execute Scraping Pipeline
    try:
        records = scraper.scrape_all_records()
    except Exception as e:
        logger.error(f"Fatal error during scraping execution: {e}", exc_info=True)
        print("\n[!] Scraping encountered an error. If running from outside the US,")
        print("    please ensure you are connected to a US VPN or specify --proxy.")
        sys.exit(1)

    elapsed_time = time.time() - start_time
    print("\n" + "=" * 80)
    print(f"[*] Scraping Completed in {elapsed_time:.2f} seconds.")
    print(f"[*] Total Records Extracted: {len(records)}")
    print("=" * 80)

    # 3. Always export local CSV and JSON backups
    local_exports = GoogleSheetsExporter.export_to_local_files(
        records=records,
        csv_path=args.output_csv,
        json_path=args.output_json,
    )
    print(f"[+] Local CSV Backup Saved  : {local_exports['csv']}")
    print(f"[+] Local JSON Backup Saved : {local_exports['json']}")

    # 4. Sync to Google Sheets
    if not args.no_sheets:
        print("\n[*] Initializing Google Sheets Synchronization...")
        exporter = GoogleSheetsExporter(
            credentials_file=args.credentials,
            sheet_id=args.sheet_id,
            sheet_name=args.sheet_name,
            worksheet_title=args.worksheet,
        )
        sheet_url = exporter.export_records(records)
        
        if sheet_url:
            print("\n" + "#" * 80)
            print("  GOOGLE SHEETS SYNC SUCCESSFUL!")
            print(f"  Destination URL: {sheet_url}")
            print("#" * 80)
            print("\n[i] Public Sharing Instructions:")
            print("    1. Open the Google Sheet URL above.")
            print("    2. Click 'Share' in the top-right corner.")
            print("    3. Under 'General access', change from 'Restricted' to 'Anyone with the link'.")
            print("    4. Set role to 'Viewer' (or 'Editor') and click 'Done'.")
        else:
            print("\n[-] Google Sheets sync was skipped or encountered an error.")
            print(f"    Check that '{args.credentials}' exists and has appropriate permissions,")
            print("    or view the records directly in the generated local CSV file.")

    print("\n[✔] Pipeline finished successfully.\n")


if __name__ == "__main__":
    main()
