# SearchIQS Ashford, CT Land Records Automated Web Scraper

A production-grade, reverse-engineered HTTP web scraper and automated Google Sheets synchronization pipeline for the **[SearchIQS Ashford, CT Land Records Portal](https://www.searchiqs.com/CTASH/)**.

---

## 📌 Project Overview

This tool automates the retrieval of municipal land records from the SearchIQS ASP.NET portal without relying on heavy browser automation engines (no Selenium, Playwright, or Puppeteer). It reverse-engineers the underlying ASP.NET WebForms state machine (`__VIEWSTATE`, `__EVENTVALIDATION`, guest session initialization, dynamic postbacks) and exports structured records directly into a formatted Google Sheet and local CSV/JSON backup files.

### 🌟 Key Capabilities
- **Pure HTTP Client (`requests.Session`)**: Zero browser overhead; maintains session persistence, cookies, and realistic browser headers.
- **ASP.NET Form State Machine**: Automatically extracts and passes `__VIEWSTATE`, `__EVENTVALIDATION`, and `__VIEWSTATEGENERATOR` tokens across all POST requests.
- **Dynamic Date Window**: Calculates search boundaries at runtime via `datetime.now()` (`To Date = Today`, `From Date = Today - 80 Days`). Never hardcoded.
- **Full Pagination Traversal**: Loops through all result pages via ASP.NET postback handling until all records are retrieved.
- **Exact 8-Field Extraction**:
  1. `Party 1`
  2. `Party 2`
  3. `Type`
  4. `Book-Page`
  5. `Date`
  6. `Description`
  7. `Additional Description`
  8. `Related`
- **Google Sheets & Local Sync**: Formats and streams records to Google Sheets via `gspread` / Google Service Account, and saves local `.csv` / `.json` exports.
- **Proxy & US-VPN Routing**: Built-in support for proxy parameters (`--proxy` or `PROXY_URL` in `.env`) to bypass Cloudflare geo-blocking.
- **Resilience & Politeness**: Automatic retry backoff and rate-limiting delays (`time.sleep`) between pagination requests.

---

## 🔗 Public Google Sheet Output

- **Live Google Sheet**: [Ashford CT Land Records - Google Sheet](https://docs.google.com/spreadsheets/d/YOUR_GOOGLE_SHEET_ID_HERE/edit?usp=sharing)
*(Replace with your actual public Google Sheet link after running the initial synchronization).*

---

## 📋 Prerequisites

1. **Python 3.9+** (Tested on Python 3.9, 3.10, 3.11, 3.12, 3.13)
2. **US-based IP Address / VPN**: The SearchIQS portal is hosted behind Cloudflare geo-filtering which restricts access from non-US regions. Ensure your machine is connected to a **US VPN** or provide a **US HTTP/HTTPS Proxy**.
3. **Google Cloud Service Account** (Optional for Google Sheets sync; if omitted, the scraper automatically saves records to `ashford_land_records.csv` and `ashford_land_records.json`).

---

## 🚀 Installation & Setup

### 1. Clone or Open the Repository
```bash
cd "Python Web Scraper Challenge"
```

### 2. Create and Activate a Virtual Environment
```bash
# Windows
python -m venv venv
venv\Scripts\activate

# Linux / macOS
python3 -m venv venv
source venv/bin/activate
```

### 3. Install Dependencies
```bash
pip install -r requirements.txt
```

### 4. Configure Environment (.env)
Copy the template configuration:
```bash
cp .env.example .env
```
Edit `.env` to specify your proxy or Google Service Account settings if applicable.

---

## 🔑 Google Sheets Service Account Setup (Step-by-Step)

To enable automatic Google Sheets synchronization:

1. **Create a Google Cloud Project**:
   - Go to [Google Cloud Console](https://console.cloud.google.com/).
   - Click **Select a Project** > **New Project**, name it (e.g., `LandRecordsScraper`), and click **Create**.

2. **Enable Google APIs**:
   - Navigate to **APIs & Services** > **Library**.
   - Search for and enable:
     - **Google Sheets API**
     - **Google Drive API**

3. **Create a Service Account**:
   - Go to **APIs & Services** > **Credentials** > **Create Credentials** > **Service Account**.
   - Set a name (e.g., `sheets-writer`) and click **Done**.

4. **Download JSON Key File**:
   - Click on the created service account email.
   - Go to the **Keys** tab > **Add Key** > **Create new key** > Select **JSON** > **Create**.
   - Save the downloaded JSON file as `credentials.json` in the project root folder.

5. **Share Your Google Spreadsheet**:
   - Open your target Google Sheet (or let the script create one).
   - Copy the service account email (e.g., `sheets-writer@project-name.iam.gserviceaccount.com`).
   - Click **Share** on your Google Sheet and grant **Editor** access to the service account email.

---

## 💻 Execution & Usage

### Basic Execution (Default 80-Day Window)
```bash
python main.py
```

### Execution with US Proxy (To bypass Geo-blocking)
```bash
python main.py --proxy "http://username:password@us-proxy-server.com:8080"
```

### Custom Google Sheet ID & Credentials
```bash
python main.py --sheet-id "1A2B3C4D5E6F7G8H9I0" --credentials "path/to/credentials.json"
```

### Run with Local CSV Export Only (Skip Google Sheets)
```bash
python main.py --no-sheets
```

### Command Line Options Reference
| Flag | Description | Default |
|---|---|---|
| `--proxy` | HTTP/HTTPS proxy URL | `None` (or `.env`) |
| `--days` | Number of days prior to today for search window | `80` |
| `--sheet-id` | Google Sheet Spreadsheet ID | `None` (or `.env`) |
| `--credentials` | Path to Google Service Account JSON | `credentials.json` |
| `--output-csv` | Local CSV backup filename | `ashford_land_records.csv` |
| `--output-json` | Local JSON backup filename | `ashford_land_records.json` |
| `--no-sheets` | Disable Google Sheets upload | `False` |
| `--verbose`, `-v` | Enable detailed debug logging | `False` |

---

## 📁 Repository Structure

```
├── config.py             # Centralized settings, dynamic date logic & defaults
├── scraper.py            # SearchIQS HTTP engine, ASP.NET state handler & parser
├── sheets_exporter.py    # Google Sheets synchronization & local file backup
├── main.py               # CLI entrypoint with argument parsing and pipeline flow
├── test_scraper.py       # Unit & integration test suite
├── requirements.txt      # Pinned Python package dependencies
├── .env.example          # Template environment variable configuration
└── README.md             # Project documentation and guide
```

---

## 🧪 Running Unit Tests

Run the test suite to verify date calculations, ASP.NET parsing, field extraction, and pagination logic:

```bash
python test_scraper.py
```

Expected output:
```
.....
----------------------------------------------------------------------
Ran 5 tests in 0.092s

OK
```

---

## 🔒 Rate Limiting & Ethics
- All requests incorporate polite delay intervals (`REQUEST_DELAY_SECONDS=1.5`).
- Automatic retry backoff prevents aggressive hammering during transient network interruptions.
- Adheres strictly to the portal's public guest records scope.
