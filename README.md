# 🦋 Butterfly-Effect

A unified monorepo consolidating seven full-stack web applications, cross-platform mobile builds, data pipelines, and Generative AI projects—preserved with their complete Git commit histories.

---

## 📂 Repository Directory

| Folder | Project Name | Description | Tech Stack | Live Demo |
| :--- | :--- | :--- | :--- | :--- |
| **[`AgriRent-CSP`](./AgriRent-CSP)** | **AgriRent (Community Service Project)** | Location-based agricultural equipment rental platform connecting farmers with equipment owners to discover, compare, and rent farming machinery nearby. | React, Vite, Tailwind CSS, JavaScript | [farmrentcsp.netlify.app](https://farmrentcsp.netlify.app/) |
| **[`Flutter-Internal-Project`](./Flutter-Internal-Project)** | **Cross-Platform Flutter Application** | Multi-platform mobile, web, and desktop application configured across Android, iOS, Web, Windows, macOS, and Linux. | Dart, Flutter, C++, CMake | — |
| **[`Dev-Days`](./Dev-Days)** | **GitHub Dev Days Showcase** | Interactive frontend web application built during the GitHub Dev Days workshop. | HTML, CSS, JavaScript | — |
| **[`Python-Web-Scraper`](./Python-Web-Scraper)** | **Automated Land Records Scraper** | High-speed HTTP scraper for the SearchIQS Ashford, CT Land Records Portal with ASP.NET WebForms state handling and automated exports to Google Sheets, CSV, and JSON. | Python, `requests`, `gspread` | — |
| **[`Amazon-ML-Challenge`](./Amazon-ML-Challenge)** | **Amazon ML Challenge Pipeline** | End-to-end machine learning and entity-resolution pipeline featuring model training, inference, pipeline testing, and submission validation. | Python, Machine Learning | — |
| **[`Hotel-Management-System`](./Hotel-Management-System)** | **StayFlow — Hotel Management System** | Full-stack hotel reservation and operations platform supporting Admin, Manager, and Guest roles, room availability browsing, and automated HTML email notifications. | Python, Flask, SQLite/SQL, HTML, SMTP | — |
| **[`AI-Workshop`](./AI-Workshop)** | **AI Workshop (RAG & LLM Suite)** | Collection of three hands-on Generative AI applications: **Mini RAG** (ChromaDB semantic search), **PDF Chatbot RAG** (document Q&A pipeline), and **AI Resume Analyzer** (Flask + OpenRouter ATS evaluator). | Python, ChromaDB, Sentence Transformers, LangChain, Flask, OpenRouter | — |

---

## 🧩 Project Highlights

### 1. [`AgriRent-CSP`](./AgriRent-CSP)
- Enables rural farmers and equipment owners to browse, filter, and book agricultural tools and machinery.
- Deployed live at **[farmrentcsp.netlify.app](https://farmrentcsp.netlify.app/)**.

### 2. [`Flutter-Internal-Project`](./Flutter-Internal-Project)
- Complete Flutter workspace (`flutter_application_1`) supporting native mobile, desktop, and web targets from a single Dart codebase.

### 3. [`Dev-Days`](./Dev-Days)
- Lightweight frontend build crafted with vanilla HTML5, CSS3, and JavaScript.

### 4. [`Python-Web-Scraper`](./Python-Web-Scraper)
- Extracts structured property and land records directly over HTTP without headless browser overhead, syncing results straight to Google Sheets (`sheets_exporter.py`), CSV, and JSON.

### 5. [`Amazon-ML-Challenge`](./Amazon-ML-Challenge)
- Modular ML workflow containing data preprocessing, model training (`models/`), automated pipeline tests (`test_pipeline.py`), and submission verification (`validate_submission.py`).

### 6. [`Hotel-Management-System`](./Hotel-Management-System)
- Multi-role hospitality management web app featuring demo database seeding (`seed_demo_data.py`), booking workflows, and asynchronous email alerts (`email_service.py`).

### 7. [`AI-Workshop`](./AI-Workshop)
- **Mini RAG:** Extracts text from PDFs, chunks content, generates `all-MiniLM-L6-v2` embeddings, and performs semantic retrieval with ChromaDB.
- **PDF Chatbot RAG:** End-to-end retrieval-augmented Q&A assistant powered by OpenRouter LLMs.
- **AI Resume Analyzer:** REST API (`POST /analyze`) evaluating resumes against target job roles with match scores, strengths, gaps, and interview questions.

---

## 👨‍💻 Author

**Eswara Sai Marre (Bobby)**  
GitHub: [@bobby720](https://github.com/bobby720)
