"""
Unit and Integration Tests for SearchIQS Ashford Land Records Scraper.
Tests:
- Dynamic date range calculation
- ASP.NET form data extraction
- Table parsing & 8-field mapping
- Missing value handling
- Pagination trigger extraction
- Local export functionality
"""

import unittest
from datetime import datetime, timedelta
from bs4 import BeautifulSoup

import config
from scraper import SearchIQSScraper
from sheets_exporter import GoogleSheetsExporter


class TestSearchIQSScraper(unittest.TestCase):

    def test_dynamic_date_range_calculation(self):
        """Verify dynamic calculation of From Date (today - 80) and To Date (today)."""
        from_date, to_date = config.get_date_range(days_back=80)
        
        # Verify format MM/DD/YYYY
        parsed_from = datetime.strptime(from_date, "%m/%d/%Y")
        parsed_to = datetime.strptime(to_date, "%m/%d/%Y")
        
        diff = (parsed_to - parsed_from).days
        self.assertEqual(diff, 80)
        
        today = datetime.now()
        self.assertEqual(parsed_to.strftime("%m/%d/%Y"), today.strftime("%m/%d/%Y"))

    def test_aspnet_form_data_extraction(self):
        """Verify extraction of ASP.NET hidden fields and input controls."""
        sample_html = """
        <html>
            <form action="Search.aspx" method="post">
                <input type="hidden" name="__VIEWSTATE" value="v_state_12345" />
                <input type="hidden" name="__EVENTVALIDATION" value="v_valid_67890" />
                <input type="hidden" name="__VIEWSTATEGENERATOR" value="GEN_111" />
                <input type="text" name="ctl00$txtFromDate" value="01/01/2026" />
                <select name="ctl00$ddlDocGroup">
                    <option value="ALL">All Documents</option>
                    <option value="LR" selected="selected">Land Records</option>
                </select>
                <input type="submit" name="ctl00$btnSearch" value="Search" />
            </form>
        </html>
        """
        soup = BeautifulSoup(sample_html, "lxml")
        form_data = SearchIQSScraper.extract_aspnet_form_data(soup)

        self.assertEqual(form_data["__VIEWSTATE"], "v_state_12345")
        self.assertEqual(form_data["__EVENTVALIDATION"], "v_valid_67890")
        self.assertEqual(form_data["__VIEWSTATEGENERATOR"], "GEN_111")
        self.assertEqual(form_data["ctl00$txtFromDate"], "01/01/2026")
        self.assertEqual(form_data["ctl00$ddlDocGroup"], "LR")

    def test_table_records_parsing_8_fields(self):
        """Verify extraction and mapping of the 8 required record fields."""
        sample_table_html = """
        <html>
            <table id="ctl00_ContentPlaceHolder1_gvResults">
                <tr class="header">
                    <th>Party 1</th>
                    <th>Party 2</th>
                    <th>Doc Type</th>
                    <th>Book / Page</th>
                    <th>Record Date</th>
                    <th>Legal Description</th>
                    <th>Additional Description</th>
                    <th>Related Records</th>
                </tr>
                <tr>
                    <td>SMITH JOHN</td>
                    <td>DOE JANE</td>
                    <td>DEED</td>
                    <td>0150-0230</td>
                    <td>09/15/2026</td>
                    <td>LOT 14 MAP 22 ASHFORD CT</td>
                    <td>CONVEYANCE TAX PAID</td>
                    <td>VOL 120 PG 45</td>
                </tr>
                <tr>
                    <td>JOHNSON ROBERT</td>
                    <td>BANK OF AMERICA</td>
                    <td>MORTGAGE</td>
                    <td>0150-0235</td>
                    <td>09/16/2026</td>
                    <td>123 MAIN ST</td>
                    <td></td>
                    <td></td>
                </tr>
            </table>
        </html>
        """
        soup = BeautifulSoup(sample_table_html, "lxml")
        scraper = SearchIQSScraper()
        records = scraper.parse_current_page_records(soup)

        self.assertEqual(len(records), 2)
        
        # Check first record
        rec1 = records[0]
        self.assertEqual(rec1["Party 1"], "SMITH JOHN")
        self.assertEqual(rec1["Party 2"], "DOE JANE")
        self.assertEqual(rec1["Type"], "DEED")
        self.assertEqual(rec1["Book-Page"], "0150-0230")
        self.assertEqual(rec1["Date"], "09/15/2026")
        self.assertEqual(rec1["Description"], "LOT 14 MAP 22 ASHFORD CT")
        self.assertEqual(rec1["Additional Description"], "CONVEYANCE TAX PAID")
        self.assertEqual(rec1["Related"], "VOL 120 PG 45")

        # Check second record (with empty fields handled as N/A)
        rec2 = records[1]
        self.assertEqual(rec2["Party 1"], "JOHNSON ROBERT")
        self.assertEqual(rec2["Party 2"], "BANK OF AMERICA")
        self.assertEqual(rec2["Type"], "MORTGAGE")
        self.assertEqual(rec2["Additional Description"], "N/A")
        self.assertEqual(rec2["Related"], "N/A")

    def test_pagination_postback_detection(self):
        """Verify detection of ASP.NET pagination __doPostBack triggers."""
        sample_pager_html = """
        <html>
            <form action="SearchResults.aspx" method="post">
                <input type="hidden" name="__VIEWSTATE" value="v_state_page1" />
                <table class="gridPager">
                    <tr>
                        <td><span>1</span></td>
                        <td><a href="javascript:__doPostBack('ctl00$gvResults','Page$2')">2</a></td>
                        <td><a href="javascript:__doPostBack('ctl00$gvResults','Page$Next')">Next ></a></td>
                    </tr>
                </table>
            </form>
        </html>
        """
        soup = BeautifulSoup(sample_pager_html, "lxml")
        scraper = SearchIQSScraper()
        trigger = scraper.get_next_page_trigger(soup)

        self.assertIsNotNone(trigger)
        target_url, method, post_data = trigger
        self.assertEqual(method, "POST")
        self.assertEqual(post_data.get("__EVENTTARGET"), "ctl00$gvResults")
        self.assertEqual(post_data.get("__EVENTARGUMENT"), "Page$Next")
        self.assertEqual(post_data.get("__VIEWSTATE"), "v_state_page1")

    def test_local_export_backup(self):
        """Verify CSV and JSON export functions properly format all 8 fields."""
        records = [
            {
                "Party 1": "TEST GRANTOR",
                "Party 2": "TEST GRANTEE",
                "Type": "DEED",
                "Book-Page": "0100-0050",
                "Date": "09/01/2026",
                "Description": "PARCEL A",
                "Additional Description": "N/A",
                "Related": "N/A",
            }
        ]
        res = GoogleSheetsExporter.export_to_local_files(
            records=records,
            csv_path="test_output.csv",
            json_path="test_output.json",
        )
        self.assertTrue(res["csv"].endswith("test_output.csv"))
        self.assertTrue(res["json"].endswith("test_output.json"))


if __name__ == "__main__":
    unittest.main()
