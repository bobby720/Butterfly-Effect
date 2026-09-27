"""
Google Sheets Exporter Module.
Handles authentication via Google Service Account (gspread + google-auth),
spreadsheet creation/connection, header formatting, batch row insertion,
and public URL generation. Also provides local CSV/JSON export backups.
"""

import os
import json
import logging
import pandas as pd
from pathlib import Path
from typing import List, Dict, Any, Optional

import gspread
from google.oauth2.service_account import Credentials

import config

logger = logging.getLogger(__name__)

SCOPES = [
    "https://www.googleapis.com/auth/spreadsheets",
    "https://www.googleapis.com/auth/drive",
]


class GoogleSheetsExporter:
    """Manages synchronization of scraped records to Google Sheets and local backups."""

    def __init__(
        self,
        credentials_file: Optional[str] = None,
        sheet_id: Optional[str] = None,
        sheet_name: Optional[str] = None,
        worksheet_title: Optional[str] = None,
    ):
        self.credentials_file = credentials_file or config.GOOGLE_SERVICE_ACCOUNT_FILE
        self.sheet_id = sheet_id or config.GOOGLE_SHEET_ID
        self.sheet_name = sheet_name or config.GOOGLE_SHEET_NAME
        self.worksheet_title = worksheet_title or config.GOOGLE_WORKSHEET_TITLE
        self.client: Optional[gspread.Client] = None
        self.spreadsheet: Optional[gspread.Spreadsheet] = None
        self.worksheet: Optional[gspread.Worksheet] = None

    def authenticate(self) -> bool:
        """
        Authenticates with Google APIs using the service account credentials JSON.
        Returns True if successful, False otherwise.
        """
        cred_path = Path(self.credentials_file)
        if not cred_path.exists():
            logger.warning(
                f"Google Service Account file not found at '{self.credentials_file}'. "
                "Google Sheets sync will be skipped (local CSV backup will still be generated)."
            )
            return False

        try:
            creds = Credentials.from_service_account_file(
                str(cred_path), scopes=SCOPES
            )
            self.client = gspread.authorize(creds)
            logger.info("Successfully authenticated with Google Sheets API.")
            return True
        except Exception as e:
            logger.error(f"Failed to authenticate with Google Sheets: {e}")
            return False

    def get_or_create_spreadsheet(self) -> Optional[gspread.Spreadsheet]:
        """
        Opens existing spreadsheet by ID/Name or creates a new one.
        """
        if not self.client:
            return None

        try:
            if self.sheet_id and self.sheet_id.strip():
                logger.info(f"Opening spreadsheet by ID: {self.sheet_id}")
                self.spreadsheet = self.client.open_by_key(self.sheet_id.strip())
            else:
                logger.info(f"Opening or creating spreadsheet with title: '{self.sheet_name}'")
                try:
                    self.spreadsheet = self.client.open(self.sheet_name)
                except gspread.exceptions.SpreadsheetNotFound:
                    logger.info(f"Spreadsheet '{self.sheet_name}' not found. Creating a new one...")
                    self.spreadsheet = self.client.create(self.sheet_name)
                    # Attempt to share as public reader (anyone with link)
                    try:
                        self.spreadsheet.share(None, perm_type="anyone", role="reader")
                        logger.info("Configured spreadsheet permissions: Publicly viewable by link.")
                    except Exception as share_err:
                        logger.warning(f"Could not automatically set public sharing permission: {share_err}")

            return self.spreadsheet
        except Exception as e:
            logger.error(f"Error accessing Google Spreadsheet: {e}")
            return None

    def get_or_create_worksheet(self) -> Optional[gspread.Worksheet]:
        """
        Gets or creates the target worksheet tab within the spreadsheet.
        """
        if not self.spreadsheet:
            return None

        try:
            try:
                self.worksheet = self.spreadsheet.worksheet(self.worksheet_title)
            except gspread.exceptions.WorksheetNotFound:
                logger.info(f"Worksheet tab '{self.worksheet_title}' not found. Creating it...")
                self.worksheet = self.spreadsheet.add_worksheet(
                    title=self.worksheet_title, rows=1000, cols=len(config.RECORD_FIELDS)
                )
            return self.worksheet
        except Exception as e:
            logger.error(f"Error accessing worksheet tab: {e}")
            return None

    def format_header(self, worksheet: gspread.Worksheet):
        """
        Formats header row with bold text, navy blue background, and freeze top row.
        """
        try:
            header_format = {
                "backgroundColor": {"red": 0.11, "green": 0.22, "blue": 0.38},  # Navy
                "textFormat": {
                    "bold": True,
                    "foregroundColor": {"red": 1.0, "green": 1.0, "blue": 1.0},
                    "fontSize": 10,
                },
                "horizontalAlignment": "CENTER",
            }
            # Format row 1 across all header columns
            worksheet.format("A1:H1", header_format)
            # Freeze row 1
            worksheet.freeze(rows=1)
        except Exception as e:
            logger.debug(f"Header formatting note: {e}")

    def export_records(self, records: List[Dict[str, Any]]) -> Optional[str]:
        """
        Uploads extracted records to the Google Sheet.
        Clears existing sheet content, writes headers, and appends records.
        Returns the public spreadsheet URL on success, or None on failure.
        """
        if not self.authenticate():
            return None

        if not self.get_or_create_spreadsheet():
            return None

        worksheet = self.get_or_create_worksheet()
        if not worksheet:
            return None

        try:
            headers = config.RECORD_FIELDS
            rows = []
            for rec in records:
                row = [str(rec.get(col, "") or "") for col in headers]
                rows.append(row)

            logger.info(f"Uploading {len(rows)} records to Google Sheet: '{self.spreadsheet.title}'...")
            
            # Clear old content
            worksheet.clear()
            
            # Prepare all data including header
            all_values = [headers] + rows
            
            # Update all cells in batch
            worksheet.update(values=all_values, range_name="A1")
            
            # Apply styling
            self.format_header(worksheet)

            sheet_url = self.spreadsheet.url
            logger.info(f"Google Sheet successfully updated: {sheet_url}")
            return sheet_url

        except Exception as e:
            logger.error(f"Failed to export records to Google Sheets: {e}")
            return None

    @staticmethod
    def export_to_local_files(
        records: List[Dict[str, Any]],
        csv_path: Optional[str] = None,
        json_path: Optional[str] = None,
    ) -> Dict[str, str]:
        """
        Exports records to local CSV and JSON files for offline viewing / validation.
        """
        csv_file = csv_path or config.OUTPUT_CSV_FILE
        json_file = json_path or config.OUTPUT_JSON_FILE

        df = pd.DataFrame(records)
        # Ensure all standard columns are present
        for col in config.RECORD_FIELDS:
            if col not in df.columns:
                df[col] = ""
        df = df[config.RECORD_FIELDS]

        df.to_csv(csv_file, index=False, encoding="utf-8-sig")
        logger.info(f"Saved local CSV export to: {Path(csv_file).resolve()}")

        with open(json_file, "w", encoding="utf-8") as f:
            json.dump(records, f, indent=2, ensure_ascii=False)
        logger.info(f"Saved local JSON export to: {Path(json_file).resolve()}")

        return {"csv": str(Path(csv_file).resolve()), "json": str(Path(json_file).resolve())}
