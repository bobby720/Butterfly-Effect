"""
SearchIQS Ashford, CT Land Records Scraper Engine.
Features:
- Pure HTTP client (requests.Session) with realistic browser headers & session persistence.
- ASP.NET WebForms state machine handling (__VIEWSTATE, __EVENTVALIDATION, etc.).
- Automated 'Search Records as Guest' flow.
- Dynamic date range calculation (MM/DD/YYYY, today and -80 days).
- Comprehensive HTML parsing for the 8 target record fields.
- Full pagination traversal across all available pages.
- Built-in rate limiting and retry backoff.
- Proxy and US VPN routing support.
"""

import re
import time
import logging
from typing import List, Dict, Any, Optional, Tuple
from urllib.parse import urljoin, parse_qs, urlparse
import requests
from bs4 import BeautifulSoup

import config

logger = logging.getLogger(__name__)


class SearchIQSScraper:
    """Production scraper for SearchIQS Land Records portals."""

    def __init__(
        self,
        base_url: Optional[str] = None,
        proxy: Optional[str] = None,
        days_back: int = 80,
    ):
        self.base_url = base_url or config.BASE_URL
        self.proxy = proxy or config.PROXY_URL
        self.days_back = days_back
        self.session = requests.Session()
        self.session.headers.update(config.DEFAULT_HEADERS)

        if self.proxy:
            logger.info(f"Configuring proxy routing: {self.proxy}")
            self.session.proxies.update(
                {"http": self.proxy, "https": self.proxy}
            )

        self.current_url = self.base_url
        self.current_soup: Optional[BeautifulSoup] = None
        self.from_date, self.to_date = config.get_date_range(self.days_back)
        logger.info(
            f"Dynamic Date Range initialized: From {self.from_date} to {self.to_date} ({self.days_back} days)"
        )

    def _request_with_retry(
        self,
        method: str,
        url: str,
        data: Optional[Dict[str, Any]] = None,
        headers: Optional[Dict[str, str]] = None,
    ) -> requests.Response:
        """
        Executes an HTTP request with exponential backoff and rate-limiting delay.
        """
        time.sleep(config.REQUEST_DELAY_SECONDS)
        req_headers = dict(self.session.headers)
        if headers:
            req_headers.update(headers)

        # Ensure Referer is updated for realistic navigation
        if self.current_url:
            req_headers["Referer"] = self.current_url

        last_exception = None
        for attempt in range(1, config.MAX_RETRIES + 1):
            try:
                logger.debug(f"HTTP {method} -> {url} (Attempt {attempt}/{config.MAX_RETRIES})")
                if method.upper() == "GET":
                    response = self.session.get(
                        url,
                        headers=req_headers,
                        timeout=config.REQUEST_TIMEOUT,
                        allow_redirects=True,
                    )
                else:
                    response = self.session.post(
                        url,
                        data=data,
                        headers=req_headers,
                        timeout=config.REQUEST_TIMEOUT,
                        allow_redirects=True,
                    )

                if response.status_code in [200, 302, 301]:
                    self.current_url = response.url
                    return response
                elif response.status_code == 403:
                    logger.error(
                        "HTTP 403 Forbidden: SearchIQS has blocked the request (often due to non-US IP / Cloudflare). "
                        "Please run under a US VPN or specify --proxy."
                    )
                    response.raise_for_status()
                else:
                    logger.warning(
                        f"HTTP {response.status_code} received from {url}. Retrying..."
                    )
            except Exception as e:
                last_exception = e
                logger.warning(f"Request attempt {attempt} failed: {e}")

            sleep_time = config.RETRY_BACKOFF_FACTOR ** attempt
            time.sleep(sleep_time)

        if last_exception:
            raise last_exception
        raise RuntimeError(f"Failed to execute HTTP {method} to {url} after {config.MAX_RETRIES} attempts.")

    @staticmethod
    def extract_aspnet_form_data(soup: BeautifulSoup) -> Dict[str, str]:
        """
        Extracts ASP.NET hidden inputs (__VIEWSTATE, __EVENTVALIDATION, __VIEWSTATEGENERATOR, etc.)
        as well as default input/select values from the active form.
        """
        form_data: Dict[str, str] = {}
        form = soup.find("form") or soup

        # Extract all input fields
        for inp in form.find_all("input"):
            name = inp.get("name")
            if not name:
                continue
            inp_type = (inp.get("type") or "text").lower()
            val = inp.get("value", "")
            if inp_type in ["checkbox", "radio"]:
                if inp.get("checked") is not None:
                    form_data[name] = val
            elif inp_type != "submit":
                form_data[name] = val

        # Extract all select fields
        for sel in form.find_all("select"):
            name = sel.get("name")
            if not name:
                continue
            selected_option = sel.find("option", selected=True) or sel.find("option")
            if selected_option and selected_option.get("value") is not None:
                form_data[name] = selected_option.get("value", "")

        return form_data

    def initialize_session_and_guest_login(self) -> bool:
        """
        Step 1: Performs GET on base URL to establish session cookies.
        Step 2: Simulates clicking 'Search Records as Guest' to authenticate as guest.
        """
        logger.info(f"Connecting to SearchIQS Portal: {self.base_url}")
        res = self._request_with_retry("GET", self.base_url)
        self.current_soup = BeautifulSoup(res.text, "lxml")

        # Check if already on the search page
        if self._is_search_page(self.current_soup):
            logger.info("Directly reached Search Interface.")
            return True

        # Look for Guest Login button / link
        guest_button = None
        for inp in self.current_soup.find_all(["input", "button", "a"]):
            val = (inp.get("value") or inp.get("id") or inp.get("name") or inp.get_text() or "").lower()
            if "guest" in val or "search records as guest" in val:
                guest_button = inp
                break

        if guest_button:
            logger.info(f"Found Guest Login trigger: <{guest_button.name} id='{guest_button.get('id', '')}'>")
            form = guest_button.find_parent("form") or self.current_soup.find("form")
            action = form.get("action") if form else ""
            target_url = urljoin(self.current_url, action) if action else self.current_url

            if guest_button.name == "a" and guest_button.get("href"):
                href = guest_button["href"]
                if href.startswith("javascript:__doPostBack"):
                    # Extract event target from __doPostBack('ctl00$...','')
                    match = re.search(r"__doPostBack\('([^']*)',\s*'([^']*)'\)", href)
                    form_data = self.extract_aspnet_form_data(self.current_soup)
                    if match:
                        form_data["__EVENTTARGET"] = match.group(1)
                        form_data["__EVENTARGUMENT"] = match.group(2)
                    res = self._request_with_retry("POST", target_url, data=form_data)
                else:
                    guest_url = urljoin(self.current_url, href)
                    res = self._request_with_retry("GET", guest_url)
            else:
                form_data = self.extract_aspnet_form_data(self.current_soup)
                btn_name = guest_button.get("name")
                btn_val = guest_button.get("value", "Search Records as Guest")
                if btn_name:
                    form_data[btn_name] = btn_val
                res = self._request_with_retry("POST", target_url, data=form_data)

            self.current_soup = BeautifulSoup(res.text, "lxml")
            logger.info("Successfully executed Guest Login.")
            return True

        # Fallback: Try navigating to Search.aspx directly
        search_url = urljoin(self.base_url, "Search.aspx")
        logger.info(f"Attempting direct navigation to {search_url}")
        res = self._request_with_retry("GET", search_url)
        self.current_soup = BeautifulSoup(res.text, "lxml")
        return True

    def _is_search_page(self, soup: BeautifulSoup) -> bool:
        """Checks if current page is the Search criteria form."""
        text = soup.get_text().lower()
        has_dates = "date" in text or "from" in text or "to" in text
        has_search_btn = bool(soup.find("input", {"type": "submit"})) or "search" in text
        return has_dates and has_search_btn

    def execute_search(self) -> BeautifulSoup:
        """
        Fills the Search Form:
        - Document Group: 'Land Records'
        - From Date: Dynamic (80 days prior to today)
        - To Date: Dynamic (Today's date)
        Submits the search POST request and returns the resulting page soup.
        """
        logger.info(f"Configuring Search Query: Group='Land Records', From={self.from_date}, To={self.to_date}")
        form = self.current_soup.find("form") or self.current_soup
        action = form.get("action") if form else ""
        target_url = urljoin(self.current_url, action) if action else self.current_url

        form_data = self.extract_aspnet_form_data(self.current_soup)

        # 1. Set Document Group to "Land Records"
        doc_group_set = False
        for sel in self.current_soup.find_all("select"):
            sel_name = sel.get("name", "")
            for opt in sel.find_all("option"):
                opt_text = opt.get_text().strip().lower()
                opt_val = opt.get("value", "")
                if "land" in opt_text or opt_text == "lr" or "land records" in opt_text:
                    form_data[sel_name] = opt_val
                    doc_group_set = True
                    logger.debug(f"Selected Document Group '{opt.get_text().strip()}' ({opt_val}) for {sel_name}")
                    break

        # 2. Inject Dynamic From Date and To Date
        from_field_found = False
        to_field_found = False

        for inp in self.current_soup.find_all("input"):
            name = inp.get("name", "")
            inp_id = inp.get("id", "").lower()
            name_lower = name.lower()

            # Identify From Date input
            if any(k in name_lower or k in inp_id for k in ["fromdate", "txtfrom", "datefrom", "startdate", "txtstart", "dtfrom"]):
                form_data[name] = self.from_date
                from_field_found = True
                logger.debug(f"Matched From Date input: {name} = {self.from_date}")
            # Identify To Date input
            elif any(k in name_lower or k in inp_id for k in ["todate", "txtto", "dateto", "enddate", "txtend", "dtto"]):
                form_data[name] = self.to_date
                to_field_found = True
                logger.debug(f"Matched To Date input: {name} = {self.to_date}")

        # Fallback date field detection if specific names were not matched
        if not (from_field_found and to_field_found):
            text_inputs = [
                inp.get("name") for inp in self.current_soup.find_all("input", {"type": lambda t: not t or t == "text"})
                if inp.get("name")
            ]
            if len(text_inputs) >= 2:
                # Often the first two date-like or text boxes on Search.aspx
                for name in text_inputs:
                    if "from" in name.lower() or "start" in name.lower():
                        form_data[name] = self.from_date
                    elif "to" in name.lower() or "end" in name.lower():
                        form_data[name] = self.to_date

        # 3. Identify Search submit button
        search_btn = None
        for btn in self.current_soup.find_all(["input", "button"]):
            b_type = (btn.get("type") or "").lower()
            b_val = (btn.get("value") or btn.get("id") or btn.get("name") or btn.get_text() or "").lower()
            if b_type == "submit" or "search" in b_val or "cmdsearch" in b_val or "btnsearch" in b_val:
                search_btn = btn
                break

        if search_btn and search_btn.get("name"):
            form_data[search_btn["name"]] = search_btn.get("value", "Search")

        logger.info(f"Submitting Search Query POST to {target_url}...")
        res = self._request_with_retry("POST", target_url, data=form_data)
        self.current_soup = BeautifulSoup(res.text, "lxml")
        return self.current_soup

    def _normalize_header(self, text: str) -> str:
        """Normalizes table header strings for fuzzy field matching."""
        clean = re.sub(r"[^a-zA-Z0-9\s]", " ", text).strip().lower()
        clean = re.sub(r"\s+", " ", clean)
        return clean

    def _build_column_index_map(self, header_cells: List[BeautifulSoup]) -> Dict[str, int]:
        """
        Maps the 8 target record fields to table column indices.
        Target fields:
        - Party 1
        - Party 2
        - Type
        - Book-Page
        - Date
        - Description
        - Additional Description
        - Related
        """
        mapping: Dict[str, int] = {}
        headers = [self._normalize_header(cell.get_text()) for cell in header_cells]
        logger.debug(f"Detected table headers: {headers}")

        for idx, h in enumerate(headers):
            if not h:
                continue
            # 1. Party 1
            if "party 1" in h or "grantor" in h or "party1" in h or "first party" in h:
                mapping["Party 1"] = idx
            # 2. Party 2
            elif "party 2" in h or "grantee" in h or "party2" in h or "second party" in h:
                mapping["Party 2"] = idx
            # 3. Type
            elif "type" in h or "doc type" in h or "record type" in h or "document type" in h or "kind" in h:
                mapping["Type"] = idx
            # 4. Book-Page
            elif "book" in h and "page" in h or "bk pg" in h or "book page" in h or "liber" in h:
                mapping["Book-Page"] = idx
            # 5. Date
            elif "date" in h or "recorded" in h or "rec date" in h or "record date" in h or "filed" in h:
                mapping["Date"] = idx
            # 6. Additional Description (check before general Description)
            elif any(k in h for k in ["addl desc", "additional desc", "additional description", "addnl", "extra desc", "remarks", "notes"]):
                mapping["Additional Description"] = idx
            # 7. Description
            elif "desc" in h or "description" in h or "legal" in h or "town" in h or "property" in h:
                if "Description" not in mapping:
                    mapping["Description"] = idx
            # 8. Related
            elif "related" in h or "cross ref" in h or "ref" in h or "rel doc" in h:
                mapping["Related"] = idx

        # Default fallback mapping if table lacks explicit header text
        if len(mapping) < 4 and len(header_cells) >= 8:
            default_keys = config.RECORD_FIELDS
            for idx, key in enumerate(default_keys):
                if idx < len(header_cells) and key not in mapping:
                    mapping[key] = idx

        return mapping

    def parse_current_page_records(self, soup: BeautifulSoup) -> List[Dict[str, str]]:
        """
        Extracts record rows from the active HTML table.
        Guarantees all 8 fields are present and cleanly formatted.
        """
        records: List[Dict[str, str]] = []
        tables = soup.find_all("table")

        results_table = None
        best_col_map: Dict[str, int] = {}
        header_row = None

        for table in tables:
            rows = table.find_all("tr", recursive=False) or table.find_all("tr")
            if not rows:
                continue

            # Check for header row
            for r in rows[:3]:
                th_or_td = r.find_all(["th", "td"])
                if len(th_or_td) >= 4:
                    col_map = self._build_column_index_map(th_or_td)
                    if len(col_map) >= 3:
                        results_table = table
                        best_col_map = col_map
                        header_row = r
                        break
            if results_table:
                break

        if not results_table:
            logger.info("No structured results table found on the current page.")
            return records

        # Process data rows
        rows = results_table.find_all("tr")
        for row in rows:
            if row == header_row:
                continue
            cells = row.find_all("td")
            if len(cells) < 3:
                continue

            # Ignore pager/pagination rows
            if row.get("class") and any("pager" in str(c).lower() for c in row.get("class", [])):
                continue
            if row.find("table"):  # Nested pager tables
                continue

            record: Dict[str, str] = {}
            for field in config.RECORD_FIELDS:
                col_idx = best_col_map.get(field)
                if col_idx is not None and col_idx < len(cells):
                    raw_val = cells[col_idx].get_text(separator=" ", strip=True)
                    # Clean up multiple whitespaces
                    clean_val = re.sub(r"\s+", " ", raw_val)
                    record[field] = clean_val if clean_val else "N/A"
                else:
                    record[field] = "N/A"

            # Validate that at least one identifying field has data
            if any(record.get(k) not in ["", "N/A"] for k in ["Party 1", "Party 2", "Book-Page", "Date", "Description"]):
                records.append(record)

        logger.info(f"Parsed {len(records)} records from current page.")
        return records

    def get_next_page_trigger(self, soup: BeautifulSoup) -> Optional[Tuple[str, str, Dict[str, str]]]:
        """
        Detects next pagination trigger (ASP.NET postback or next button/link).
        Returns (action_url, method, post_data) or None if last page reached.
        """
        # Look for pager links or buttons
        pager = soup.find(class_=lambda c: c and "pager" in c.lower()) or soup

        # 1. Search for 'Next' / '>' / numeric page links
        next_link = None
        for a in pager.find_all("a"):
            text = a.get_text().strip().lower()
            href = a.get("href", "")
            if text in ["next", ">", ">>", "next >", "next page"] or "page$next" in href.lower():
                next_link = a
                break

        if next_link:
            href = next_link.get("href", "")
            form_data = self.extract_aspnet_form_data(soup)
            form = soup.find("form")
            action = form.get("action") if form else ""
            target_url = urljoin(self.current_url, action) if action else self.current_url

            if "javascript:__doPostBack" in href:
                match = re.search(r"__doPostBack\('([^']*)',\s*'([^']*)'\)", href)
                if match:
                    form_data["__EVENTTARGET"] = match.group(1)
                    form_data["__EVENTARGUMENT"] = match.group(2)
                    return target_url, "POST", form_data

            elif href and not href.startswith("javascript:"):
                return urljoin(self.current_url, href), "GET", {}

        # 2. Check for next submit button
        next_btn = soup.find(["input", "button"], {"value": lambda v: v and ("next" in v.lower() or ">" in v)})
        if next_btn and next_btn.get("name"):
            form_data = self.extract_aspnet_form_data(soup)
            form_data[next_btn["name"]] = next_btn.get("value", "Next")
            form = soup.find("form")
            action = form.get("action") if form else ""
            target_url = urljoin(self.current_url, action) if action else self.current_url
            return target_url, "POST", form_data

        return None

    def scrape_all_records(self) -> List[Dict[str, str]]:
        """
        Orchestrates full scraping workflow:
        1. Initialize Session & Guest Access
        2. Set dynamic date range & Submit Search
        3. Iterate pagination loop until no further pages exist
        Returns total list of extracted records.
        """
        all_records: List[Dict[str, str]] = []
        page_num = 1

        logger.info("=== Starting SearchIQS Ashford Scraping Pipeline ===")
        
        # Step 1: Session & Guest Login
        success = self.initialize_session_and_guest_login()
        if not success:
            logger.error("Failed to complete Guest Login step.")
            return all_records

        # Step 2: Submit Search Criteria
        self.execute_search()

        # Step 3: Pagination Loop
        while True:
            logger.info(f"--- Processing Page {page_num} ---")
            page_records = self.parse_current_page_records(self.current_soup)
            
            if not page_records and page_num == 1:
                # Check for "No records found" or empty message
                page_text = self.current_soup.get_text()
                if "no records" in page_text.lower() or "0 results" in page_text.lower():
                    logger.info("Search returned 0 records for the selected 80-day window.")
                    break

            all_records.extend(page_records)

            # Check pagination
            next_trigger = self.get_next_page_trigger(self.current_soup)
            if not next_trigger:
                logger.info("Reached the last page of results.")
                break

            target_url, method, post_data = next_trigger
            page_num += 1
            logger.info(f"Navigating to Page {page_num}...")

            if method == "POST":
                res = self._request_with_retry("POST", target_url, data=post_data)
            else:
                res = self._request_with_retry("GET", target_url)

            self.current_soup = BeautifulSoup(res.text, "lxml")

        logger.info(f"=== Scraping Completed: Extracted {len(all_records)} total records across {page_num} pages ===")
        return all_records
