# SIT University Website & Management Platform
## Comprehensive Technical Documentation & Client Handover Guide

**Handover review** · 1 December 2026 · Source `d9227f0` on `main` · Updated 3 December 2026.

The source is ready for handover. Production sign-off depends on the receiving team verifying service access, restoring the database and media, rotating credentials, and securing applicant attachments. See [the handover checklist](#15-client-handover-checklist).

---

## 1. Executive Summary & Project Overview

### 1.1 Project Description
The **SIT University Website & Management Platform** is a full-stack digital solution engineered for the **Sengsavanh Institute of Technology (SIT)**. The platform combines a public-facing university portal with an administrative Content Management System (CMS), student admissions workflow, inquiry tracking, localized content in English, Lao, and Chinese, media storage, and system telemetry.

### 1.2 Key Objectives Delivered
- **Public university portal** covers academic programs, departments, faculty profiles, campus facilities, student life, news, events, and institutional history.
- **Public languages** include English, Lao, and Chinese. The CMS interface is in English, and localized content editors support all three languages.
- **Administrative CMS** uses JWT authentication for staff to edit content, manage admissions, track inquiries, and browse media.
- **Online admissions and inquiries** include public forms, staff review, and automated Resend notifications.
- **Media storage** uses SeaweedFS S3, with fallback to the SeaweedFS filer and then local disk.
- **Monitoring** uses Prometheus metrics from the frontend and backend.

---

## 2. System Architecture

```mermaid
flowchart TB
    subgraph Clients["Clients / Users"]
        PublicUsers["Prospective Students & Public Visitors"]
        AdminUsers["University Administrators & Staff"]
    end

    subgraph Frontend["Frontend Layer (Next.js 16 / React 19)"]
        PublicApp["Public Portal (/about, /academics, /admissions, etc.)"]
        AdminApp["Admin Dashboard (/admin/*)"]
        I18nEngine["Localization (EN / LA / ZH)"]
        ApiClient["Typed API Client (lib/api)"]
    end

    subgraph Backend["Backend Layer (NestJS 11)"]
        AuthGuard["JWT Authentication & Guards"]
        ApiModules["Feature Modules (Admissions, Programs, News, Events, etc.)"]
        EmailService["Resend Email Integration"]
        UploadService["S3 / Filer / Local Storage"]
        PrismaORM["Prisma ORM Client 6.x"]
    end

    subgraph Persistence["Storage & Infrastructure"]
        PostgresDB[("PostgreSQL Database")]
        SeaweedCluster["SeaweedFS Cluster (Master, Volume, Filer, S3)"]
        DiskUploads["Local Uploads Folder (Fallback)"]
        Prometheus["Prometheus Metrics Collector"]
    end

    PublicUsers -->|HTTPS / Port 3000| PublicApp
    AdminUsers -->|HTTPS / Port 3000| AdminApp
    PublicApp --> I18nEngine
    PublicApp --> ApiClient
    AdminApp --> ApiClient
    ApiClient -->|Public API / Port 5000| ApiModules
    ApiClient -->|Protected API / Bearer token| AuthGuard
    AuthGuard --> ApiModules
    ApiModules --> PrismaORM
    ApiModules --> EmailService
    ApiModules --> UploadService
    PrismaORM --> PostgresDB
    UploadService --> SeaweedCluster
    UploadService --> DiskUploads
    Backend -.->|/api/metrics| Prometheus
    Frontend -.->|/api/metrics| Prometheus
```

---

## 3. Technology Stack

### 3.1 Frontend Stack
| Component | Technology | Version | Purpose |
| :--- | :--- | :--- | :--- |
| **Framework** | Next.js (App Router) | `16.3.1` | Server-Side Rendering (SSR), Static Generation (SSG), and routing |
| **Core UI** | React | `19.2.8` | Declarative component model |
| **Styling** | Tailwind CSS / PostCSS | `^4.0.0` | Modern, responsive, utility-first styling |
| **Icons** | Lucide React | `^1.31.0` | Accessible, consistent vector iconography |
| **Language** | TypeScript | `^5.0.0` | Static typing and compile-time safety |
| **Telemetry** | prom-client | `^15.1.3` | Next.js endpoint metrics collection |

### 3.2 Backend Stack
| Component | Technology | Version | Purpose |
| :--- | :--- | :--- | :--- |
| **Framework** | NestJS | `11.0.1` | Enterprise modular backend framework |
| **Language** | TypeScript / Node.js | Node.js / TypeScript | Type-safe backend application logic |
| **ORM** | Prisma ORM | `6.19.3` | Schema definition, schema synchronization, and queries |
| **Database** | PostgreSQL | Deployment-specific | Relational database storage |
| **Auth & Security** | Passport + JWT + BcryptJS | `^0.7` / `^11.0` | Bearer token authentication & hashed passwords |
| **Validation** | class-validator + class-transformer | `^0.15` / `^0.5` | Input DTO schema validation and transformation |
| **Email Service** | Resend SDK | `^6.21.0` | Transactional email delivery for admissions & inquiries |
| **Object Storage** | @aws-sdk/client-s3 + Multer | `^3.1113.0` | File uploads to S3-compatible storage or disk |
| **Telemetry** | prom-client | `^15.1.3` | Custom Prometheus metrics endpoint |

### 3.3 Infrastructure & Storage
| Component | Tool | Purpose |
| :--- | :--- | :--- |
| **Distributed Object Store** | SeaweedFS | High-throughput distributed storage for images, documents, and media |
| **Containerization** | Docker & Docker Compose | Container orchestration for SeaweedFS and Prometheus |
| **Monitoring** | Prometheus | Real-time time-series telemetry aggregator |
| **Process Management** | PM2 / Systemd / Shell Nohup | Production and staging background process supervision |

---

## 4. Repository Directory Structure

```text
SIT_Development/
├── docs_and_guidelines/              # Technical documentation and restore guide
│   ├── document.md
│   ├── document.docx
│   └── guidelines.md
├── AGENT.md                          # Technical specification & architecture rules
├── postgres-compose.yml             # Local PostgreSQL container and volume
├── compose.dev.yml                   # Local SeaweedFS and Prometheus services
├── seaweedfs-compose.yml             # Legacy split SeaweedFS Compose stack
├── seaweedfs-staging.yml             # Staging lightweight SeaweedFS configuration
├── dev-scripts/                      # Local development launchers
│   ├── start-dev.sh                  # Start the stack in Bash
│   ├── stop-dev.sh                   # Stop the stack in Bash
│   ├── start-dev.ps1                 # Start the stack in Windows PowerShell
│   └── stop-dev.ps1                  # Stop the stack in Windows PowerShell
├── staging-scripts/                  # Alpine VPS deployment and shutdown
│   ├── deploy-staging.sh
│   └── stop-staging.sh
├── backups/                         # Local restore script and private archive directories
│   ├── restore-local.sh
│   └── rewrite-local-media.sql
├── prometheus/
│   ├── prometheus-dev.yml            # Metrics for the combined development stack
│   └── prometheus.yml                # Metrics for the legacy split stack
├── university_backend/               # NestJS Backend Application
│   ├── .env.example                  # Environment template for backend
│   ├── package.json                  # Backend dependencies and scripts
│   ├── nest-cli.json                 # NestJS CLI configuration
│   ├── tsconfig.json                 # TypeScript compiler configuration
│   ├── prisma/
│   │   ├── schema.prisma             # Primary Prisma schema & entity definitions
│   │   ├── seed.ts                   # Replaces sample content on a disposable database
│   │   └── updates/                 # Targeted schema and data update SQL
│   ├── uploads/                      # Local fallback directory for media uploads
│   └── src/
│       ├── main.ts                   # Entry point (CORS, Pipes, Static assets, Port)
│       ├── app.module.ts             # Root module aggregating all feature modules
│       ├── auth/                     # JWT authentication, guards, and login controller
│       ├── admins/                   # Admin user CRUD and profile management
│       ├── admissions/               # Admission requirements, materials, FAQs, timelines
│       ├── applications/             # Student application submissions & status management
│       ├── request-info/             # Public inquiry submissions & tracking
│       ├── departments/              # Academic departments & statistics
│       ├── programs/                 # Degree programs (Bachelor, Master, PhD)
│       ├── faculty/                  # Faculty and lecturer profiles
│       ├── program-directors/        # Program leadership profiles
│       ├── campus-facilities/        # Campus buildings, labs, and interactive facility modals
│       ├── student-life/             # Student activities, galleries, and categories
│       ├── news/                     # University news articles and view counts
│       ├── events/                   # Campus events, schedules, and registration
│       ├── spotlights/               # Student, faculty, and alumni testimonials
│       ├── partners/                 # Academic and industry partner logos
│       ├── core-values/              # Institutional pillars and values
│       ├── hero/                     # Dynamic hero banners for all pages
│       ├── about/                    # Founder, leadership members, history timeline, vision/mission
│       ├── contact/                  # Campus contact details, maps, phones, office hours
│       ├── dashboard/                # Admin metrics aggregation & quick stats
│       ├── email/                    # Resend integration for automated notifications
│       ├── uploads/                  # Dual-storage upload service (S3/SeaweedFS & Local disk)
│       ├── metrics/                  # Prometheus metrics controller & collectors
│       └── prisma/                   # Prisma client wrapper service
└── university_frontend/              # Next.js 16 Application (Public Portal & Admin)
    ├── package.json                  # Frontend dependencies and scripts
    ├── next.config.ts                # Next.js config (standalone build, remote image domains)
    ├── postcss.config.mjs            # PostCSS configuration for Tailwind v4
    ├── tsconfig.json                 # TypeScript compiler configuration
    ├── public/                       # Static public assets, favicons, logos, sample images
    ├── context/
    │   ├── AuthContext.tsx           # Admin authentication state & token management
    │   └── LanguageContext.tsx       # Public language preference (EN / LA / ZH)
    ├── lib/
    │   ├── api/                      # Strongly-typed API client modules
    │   │   ├── client.ts             # Base fetcher with JWT headers & error handling
    │   │   ├── types.ts              # Universal TypeScript data interfaces
    │   │   ├── auth.ts               # Auth login & user verification calls
    │   │   ├── content.ts            # Dynamic CMS content endpoints
    │   │   ├── academics.ts          # Department & program endpoints
    │   │   ├── admissions.ts         # Admissions & application submission endpoints
    │   │   ├── news.ts & events.ts   # News and events endpoints
    │   │   └── upload.ts             # Media upload integration
    │   └── i18n/
    │       ├── index.ts              # Dictionary resolver
    │       └── dictionaries/
    │           ├── en.ts             # English language dictionary
    │           ├── la.ts             # Lao language dictionary
    │           ├── zh.ts             # Chinese language dictionary
    │           └── zh-ui.ts          # Additional Chinese UI text
    ├── components/
    │   ├── layout/                   # Header, Navbar, Footer, MobileNav, LanguageSwitcher
    │   ├── home/                     # Hero, Stats, Programs, Spotlights, Partners, News widgets
    │   ├── academics/                # Program grids, curriculum views, director cards
    │   ├── admissions/               # Requirements checklist, timeline, tuition calculator
    │   ├── about/                    # Founder quote, leadership grid, interactive history timeline
    │   └── ui/                       # Reusable buttons, modals, dropdowns, inputs
    └── app/
        ├── layout.tsx                # Root HTML layout with font loaders and providers
        ├── globals.css               # Global styling, theme tokens, and typography
        ├── page.tsx                  # Home page
        ├── about/                    # About SIT page
        ├── academics/                # Academics overview & program catalogue
        ├── departments/              # Department detail pages (`[slug]`)
        ├── admissions/               # Admissions overview page
        ├── apply-now/                # Multi-step online admission application form
        ├── request-info/             # Information request form
        ├── how-to-apply/             # Step-by-step application guidance & downloads
        ├── life-at-sit/              # Student life, campus facilities & clubs
        ├── collaborations/           # Partner universities & industry alliances
        ├── news/                     # News listing and article viewer (`[slug]`)
        ├── events/                   # Event listing and registration viewer (`[slug]`)
        ├── contact/                  # Interactive contact details & feedback form
        ├── api/metrics/              # Frontend Prometheus metrics endpoint
        └── admin/                    # Admin dashboard and login routes
            ├── layout.tsx            # Admin sidebar navigation, header, auth guard
            ├── page.tsx              # Admin home / redirect to dashboard
            ├── login/                # Admin authentication login portal
            ├── dashboard/            # High-level metrics, inquiries, recent applications
            ├── applications/         # Student application review & status management
            ├── request-info/         # Information inquiry management
            ├── hero/                 # Hero banners manager
            ├── departments/          # Academic department manager
            ├── programs/             # Program manager
            ├── faculty/              # Faculty member manager
            ├── news/                 # News articles publisher
            ├── events/               # Events scheduler
            ├── campus/               # Campus facilities manager
            ├── student-life/         # Student life activities manager
            ├── spotlights/           # Testimonials & spotlights manager
            ├── partners/             # Partner organizations manager
            ├── admissions/           # Requirements, timelines & FAQs manager
            ├── how-to-apply/         # Application downloadable materials manager
            ├── about/                # Founder, leadership, history, vision & mission manager
            ├── contact/              # Contact info & office hours manager
            ├── social-links/         # Social media links manager
            └── media/                # File and media asset browser
```

---

## 5. Environment Variables & Configuration

### 5.1 Backend Environment Configuration (`university_backend/.env`)

Use [the backend template](../university_backend/.env.example) for variable names. Supply environment-specific credentials through the university's secret manager. Generate unique values for `JWT_SECRET` and `ADMIN_PASSWORD`; the application has built-in defaults, and the local settings at review time matched those defaults. Verify the deployed values separately.


| Variable | Required | Default / Example | Purpose |
| :--- | :---: | :--- | :--- |
| `DATABASE_URL` | **Yes** | `postgres://user:pass@host:5432/db?sslmode=require` | PostgreSQL database connection string |
| `PORT` | No | `5000` | HTTP port where NestJS listens |
| `JWT_SECRET` | **Yes** | Unique secret from the secret manager | Secret key used to sign and verify JWT tokens |
| `BACKEND_PUBLIC_URL`| No | `http://localhost:5000` | Public backend URL for asset prefixes |
| `ADMIN_EMAIL` | **Yes** | `admin@sit.edu.la` | Primary admin email used on backend startup |
| `ADMIN_PASSWORD` | **Yes** | Unique password from the secret manager | Password enforced for the configured primary account on backend startup |
| `ADMIN_NAME` | No | `SIT Super Admin` | Full name of primary administrator |
| `S3_ENDPOINT` | No | `http://localhost:8333` | S3 API endpoint (SeaweedFS or AWS) |
| `S3_REGION` | No | `us-east-1` | S3 region identifier |
| `S3_BUCKET` | No | `university-media` | Bucket name for uploaded assets |
| `S3_FORCE_PATH_STYLE`| No| `true` | Required for SeaweedFS / MinIO path-style URLs |
| `S3_ACCESS_KEY_ID` | No | Deployment-specific | S3 access key ID when required by the storage service |
| `S3_SECRET_ACCESS_KEY`| No| Deployment-specific | S3 secret access key when required by the storage service |
| `S3_PUBLIC_URL` | No | `http://localhost:5000/uploads` | Public backend URL that serves uploaded files from SeaweedFS or local disk |
| `FILER_ENDPOINT` | No | `http://localhost:8888` | Internal SeaweedFS HTTP filer endpoint |
| `RESEND_API_KEY` | No | Deployment-specific | API key from Resend for transactional emails |
| `RESEND_FROM_EMAIL` | No | `SIT Admissions <onboarding@resend.dev>` | Verified sender address for outgoing emails |
| `ADMIN_NOTIFICATION_EMAIL`| No | Deployment-specific | Set the monitored admissions mailbox for new application and inquiry alerts |

### 5.2 Frontend Environment Configuration (`university_frontend/.env.local` or `.env.production`)

| Variable | Required | Default / Example | Purpose |
| :--- | :---: | :--- | :--- |
| `NEXT_PUBLIC_API_URL` | **Yes** | `http://localhost:5000/api` | Browser-reachable API base URL, including `/api`. Set before running the frontend build. |

---

## 6. Database Schema & Data Models

PostgreSQL is managed through Prisma. Localized fields follow the naming convention `fieldName` for English, `fieldNameLa` for Lao, and `fieldNameZh` for Chinese. The schema is in [schema.prisma](../university_backend/prisma/schema.prisma) and targeted updates are described in [the SQL update notes](../university_backend/prisma/updates/README.md).

### 6.1 Entity Overview Table

| Model | Description | Key Relationships |
| :--- | :--- | :--- |
| **`Admin`** | Administrative users with hashed credentials and roles (`SUPER_ADMIN`, `ADMIN`, `EDITOR`) | Standalone |
| **`Hero`** | Page-specific hero banners (Title, Subtitle, CTA buttons, Background images/video) | Keyed by the unique `page` string |
| **`CoreValue`** | Institutional values, icons, and descriptions | Standalone |
| **`Major`** | Academic majors with slugs and descriptions | Standalone |
| **`Department`** | Academic departments with statistics, career outcomes, and labs | Has many `Program`, `Faculty` |
| **`Program`** | Degree programs (Bachelor, Master, PhD) with curriculum and duration | Belongs to `Department`, has many `ProgramDirector` |
| **`Faculty`** | Faculty and lecturer profiles with biography and department | Belongs to `Department` |
| **`ProgramDirector`**| Leadership profiles for specific degree programs | Belongs to `Program` |
| **`Spotlight`** | Student, Faculty, and Alumni quotes and success stories | Standalone |
| **`Partner`** | Academic university and industry partner affiliations | Standalone |
| **`CampusFacility`** | Campus amenities, laboratories, libraries with interactive modal content | Standalone |
| **`News`** | University news articles with categories, slugs, authors, and view counters | Standalone |
| **`Event`** | Upcoming events, schedules, locations, and registration links | Standalone |
| **`StudentLife`** | Extracurricular activities, student clubs, and photo galleries | Standalone |
| **`Founder`** | Institutional founder biography, portrait, and inspirational quote | Standalone |
| **`Member`** | Board of Trustees, University Council, and Advisory Board members | Categorized |
| **`History`** | Milestone timeline items ordered by year | Standalone |
| **`VisionMission`** | Institutional vision, mission statements, and core strategic pillars | Standalone |
| **`ContactInfo`** | Campus locations, phone directory, email contacts, and office hours | Standalone |
| **`ApplicationTimeline`**| Admission intake cycles (Fall, Spring, Open) with deadlines and status | Standalone |
| **`ApplicationReminder`**| Important admission deadline reminders and alerts | Standalone |
| **`AdmissionRequirement`**| Degree-level requirements (Undergraduate, Graduate, International) | Standalone |
| **`AdmissionFaq`** | Frequently asked questions regarding admissions | Standalone |
| **`ApplicationMaterial`**| Downloadable application forms, brochures, and PDF guides | Standalone |
| **`Application`** | Full student online enrollment application with personal info and documents | Standalone |
| **`RequestInfo`** | Prospective student information inquiry submissions | Standalone |
| **`Media`** | Uploaded asset registry (URL, MIME type, size) | Standalone |

---

## 7. REST API Endpoints Reference

The NestJS API uses the `/api` prefix. Individual uploaded files are served at `/uploads/:filename`. Protected routes require the `Authorization: Bearer <token>` header. The current `AdminGuard` checks for a valid admin account and the routes below share that guard.

### 7.1 Authentication & Admins (`/api/auth`, `/api/admins`)
- `POST /api/auth/login` authenticates an admin with email and password and returns a JWT and profile.
- `POST /api/auth/logout` acknowledges logout. The frontend clears the stored token.
- `GET /api/auth/me`: Get current logged-in admin identity (Protected).
- `GET /api/admins`: List all registered administrators (Protected).
- `GET /api/admins/:id` retrieves an administrator by ID (Protected).
- `POST /api/admins`: Create an administrator (Protected).
- `PATCH /api/admins/:id`: Update administrator role or details (Protected).
- `DELETE /api/admins/:id`: Delete administrator account (Protected).

### 7.2 Academic Content (`/api/departments`, `/api/programs`, `/api/faculty`, `/api/program-directors`)
- `GET /api/departments` lists departments with their published programs and faculty.
- `GET /api/departments/:idOrSlug`: Retrieve a department by ID or slug.
- `POST /api/departments`: Create new department (Protected).
- `PUT /api/departments/:id`: Update department details and statistics (Protected).
- `DELETE /api/departments/:id`: Remove department (Protected).
- `GET /api/programs` lists published academic programs by default.
- `GET /api/programs/:idOrSlug`: Retrieve program details, focus areas, and directors.
- `POST /api/programs`: Create new program (Protected).
- `PUT /api/programs/:id`: Update program (Protected).
- `DELETE /api/programs/:id`: Remove program (Protected).
- `GET /api/faculty`: List faculty members (supports `?departmentId=` and `?isFeatured=true`).
- `POST /api/faculty` | `PUT /api/faculty/:id` | `DELETE /api/faculty/:id`: Faculty CRUD (Protected).
- `GET /api/program-directors`: List program directors.
- `POST /api/program-directors` | `PUT /api/program-directors/:id` | `DELETE /api/program-directors/:id`: Director CRUD (Protected).

### 7.3 Admissions & Applications (`/api/admissions`, `/api/applications`, `/api/request-info`)
- `GET /api/admissions/timeline`: Retrieve application intake cycles and deadlines.
- `POST /api/admissions/timeline` | `PUT /api/admissions/timeline/:id` | `DELETE /api/admissions/timeline/:id`: Timeline management (Protected).
- `GET /api/admissions/reminders`: List application reminders. Protected writes use `POST /api/admissions/reminders`, `PUT /api/admissions/reminders/:id`, and `DELETE /api/admissions/reminders/:id`.
- `GET /api/admissions/requirements`: Retrieve admission requirements by degree level.
- `POST /api/admissions/requirements` | `PUT /api/admissions/requirements/:id` | `DELETE /api/admissions/requirements/:id`: Requirements management (Protected).
- `GET /api/admissions/faqs`: Retrieve admission FAQs.
- `POST /api/admissions/faqs` | `PUT /api/admissions/faqs/:id` | `DELETE /api/admissions/faqs/:id`: FAQ management (Protected).
- `GET /api/admissions/materials`: Retrieve downloadable admission brochures and forms.
- `POST /api/admissions/materials` | `PUT /api/admissions/materials/:id` | `DELETE /api/admissions/materials/:id`: Materials management (Protected).
- `POST /api/applications`: Submit new student application (Public). Triggers confirmation email to student and alert email to admin.
- `GET /api/applications`: List all submitted student applications with filter options (Protected).
- `GET /api/applications/:id`: View detailed application dossier (Protected).
- `PATCH /api/applications/:id/status`: Update status (`PENDING`, `REVIEWED`, `ACCEPTED`, `REJECTED`) and internal review notes (Protected).
- `DELETE /api/applications/:id` deletes an application record (Protected).
- `POST /api/request-info`: Submit prospective student inquiry (Public). Triggers confirmation email to user and notification to staff.
- `GET /api/request-info`: List all inquiries (Protected).
- `GET /api/request-info/:id` retrieves an inquiry (Protected).
- `PATCH /api/request-info/:id/status`: Update inquiry status (`PENDING`, `CONTACTED`, `RESOLVED`) (Protected).
- `DELETE /api/request-info/:id` deletes an inquiry record (Protected).

### 7.4 Public Institutional Information (`/api/about`, `/api/contact`, `/api/news`, `/api/events`, `/api/student-life`)
- `GET /api/about/founder`: Founder profile, quote, and biography.
- `PUT /api/about/founder`: Update founder info (Protected).
- `GET /api/about/members`: Board of Trustees and Council members list.
- `POST /api/about/members` | `PUT /api/about/members/:id` | `DELETE /api/about/members/:id`: Member management (Protected).
- `GET /api/about/history`: Historical milestones ordered chronologically.
- `POST /api/about/history` | `PUT /api/about/history/:id` | `DELETE /api/about/history/:id`: History management (Protected).
- `GET /api/about/vision-mission`: Vision, mission, and core strategic pillars.
- `PUT /api/about/vision-mission`: Update vision & mission (Protected).
- `GET /api/contact`: Get university contact info, multi-location map embeds, phone list, office hours.
- `PUT /api/contact`: Update contact details and social links (Protected).
- `GET /api/news`: List news articles (supports pagination and category filter).
- `GET /api/news/:idOrSlug`: Get single news article (increments view counter automatically).
- `POST /api/news` | `PUT /api/news/:id` | `DELETE /api/news/:id`: News CRUD (Protected).
- `GET /api/events`: List upcoming and past events.
- `GET /api/events/:idOrSlug`: Get event details.
- `POST /api/events` | `PUT /api/events/:id` | `DELETE /api/events/:id`: Events CRUD (Protected).
- `GET /api/student-life`: Extracurricular activities, facilities, and photo galleries.
- `POST /api/student-life` | `PUT /api/student-life/:id` | `DELETE /api/student-life/:id`: Student life CRUD (Protected).
- `GET /api/campus-facilities`: Campus amenities and laboratory cards.
- `POST /api/campus-facilities` | `PUT /api/campus-facilities/:id` | `DELETE /api/campus-facilities/:id`: Facilities CRUD (Protected).
- `GET /api/spotlights`: Testimonials and spotlights.
- `GET /api/partners`: University and industry partner logos.
- `GET /api/core-values`: Institutional values list.
- `GET /api/hero/:page`: Get banner content for specified page (`HOME`, `ABOUT`, `ACADEMICS`, `ADMISSIONS`, `LIFE_AT_SIT`, `COLLABORATIONS`).

### 7.5 Uploads, Metrics & Dashboard (`/api/uploads`, `/api/metrics`, `/api/dashboard`)
- `POST /api/uploads`: Public multipart upload using the `file` field. The current limit is 50 MB per upload. Returns a public URL.
- `GET /api/uploads`: List uploaded media records (Protected).
- `GET /uploads/:filename`: Retrieve an uploaded file by its public URL.
- `GET /api/metrics`: Prometheus metrics export endpoint for telemetry scrapers.
- `GET /api/dashboard/stats`: Aggregated summary statistics for the admin dashboard (Protected).

---

## 8. Internationalization

- The public language switcher offers English (`EN`), Lao (`LA`), and Chinese (`ZH`). [LanguageContext](../university_frontend/context/LanguageContext.tsx) saves the public preference in the browser and keeps the admin interface in English. Visiting `/admin` preserves the selected public language.
- UI dictionaries live in [the frontend i18n directory](../university_frontend/lib/i18n/dictionaries). Components use `const { lang, setLang, t } = useLanguage();`.
- Localized CMS data uses the base English field and optional `La` and `Zh` fields. [getLocalizedContent](../university_frontend/lib/i18n/content.ts) falls back to English when a translation is blank. Staff can enter translations in the applicable content editors.
- The [Chinese SQL update](../university_backend/prisma/updates/20261114_chinese_translations.sql) fills missing Chinese fields only where the English text matches known seed content. Existing translations and custom content are preserved. Review custom translations and campus contact fields in all three languages before sign-off.

---

## 9. Storage Architecture

The backend tries SeaweedFS S3 first, then the SeaweedFS HTTP filer, then `university_backend/uploads/` on local disk. It records the URL, original filename, MIME type, and size in PostgreSQL. The backend serves local files and can proxy SeaweedFS objects through `/uploads/:filename`. Verify the configured public URL from a browser outside the server.

- The local launcher starts the combined SeaweedFS service and Prometheus from `compose.dev.yml`. Staging uses the combined SeaweedFS service in `seaweedfs-staging.yml`.
- Preserve the deployed local uploads directory even when SeaweedFS is primary. An incident or outage can leave media in both places.
- **Applicant attachments need private storage before live collection.** The application form currently uses the shared public upload endpoint, which accepts any MIME type up to the size limit. Anyone with an attachment URL can retrieve the file. Move applicant documents to private storage with authenticated staff access, enforce file type validation, and review existing attachment access if admissions is already live.

---

## 10. Email Notification System (Resend)

The backend integrates [Resend](../university_backend/src/email/email.service.ts). Form submissions are saved before the application attempts delivery in the background. Confirm delivery to both the submitter and the staff mailbox during acceptance testing. When the API key is absent, the backend logs a mock send.

### 10.1 Automated Email Triggers
1. **Student Application Submitted**:
   - **Student Email**: Sends a confirmation containing applicant name, reference number, intended program, and next steps in the evaluation process.
   - **Admin Notification**: Sends a notification to `ADMIN_NOTIFICATION_EMAIL` with applicant qualifications, contact details, and a direct link to the Admin Review Portal.
2. **Information Request Submitted**:
   - **User Email**: Sends a thank-you note with links to download the academic prospectus.
   - **Admin Notification**: Alerts the admissions office about the prospective student inquiry and their selected programs of interest.

---

## 11. Local Development Quick Start Guide

### 11.1 Prerequisites

Use Node.js and npm versions compatible with both lockfiles. The local stack was tested with Node.js `26.13.1`, npm `11.20.0`, and Docker Compose `5.8.1`. The launcher requires access to a local Docker engine. On Windows, use Docker Desktop in Linux container mode and an Ubuntu WSL terminal for the initial restore.

Run command examples from the repository root. Follow [the restore and launcher prerequisites](guidelines.md#before-running-restore-localsh) for the private Docker settings, backup files, and app environment variables.

### 11.2 Restore the local data

Run the following once against an empty local PostgreSQL database. The script starts PostgreSQL if needed, imports SeaweedFS and disk-fallback uploads, and rewrites stored media URLs for the local backend.

```bash
./backups/restore-local.sh
```

For a fresh checkout, configure both app environment files, install the dependencies in each app, and generate Prisma in `university_backend/` before launching. The restore already loads the schema and CMS records. The Prisma seed replaces editable CMS content and is intended for disposable databases. [Local setup steps](guidelines.md#before-running-start-devsh)

### 11.3 Start and stop development

Use the Bash command to start the local stack.

```bash
./dev-scripts/start-dev.sh
```

Windows users can start the same stack from PowerShell.

```powershell
.\dev-scripts\start-dev.ps1
```

Both launchers start the same Compose project and the frontend and backend. They print the frontend URL at startup and report readiness after checking both apps. Ctrl+C stops the apps. To stop the apps and Docker services while preserving their volumes, use `./dev-scripts/stop-dev.sh` or `.\dev-scripts\stop-dev.ps1` from the repository root.

### 11.4 Local service addresses

- **Public portal** runs at `http://localhost:3000`.
- **Admin dashboard** runs at `http://localhost:3000/admin`.
- **Backend API** runs at `http://localhost:5000/api`.
- **PostgreSQL** runs at `127.0.0.1:55432` with database `sit_local`.
- **SeaweedFS** uses ports `8333` for S3, `8888` for the filer, and `9333` for the master.
- **Prometheus** runs at `http://127.0.0.1:9000`.

---

## 12. Staging & Production Deployment Guide

### 12.1 Alpine Staging Script

Configure the staging backend environment before deploying. The script builds both apps, synchronizes the staging schema, applies the Chinese translation SQL, and checks the SeaweedFS master when Docker is available. It supplies the public frontend API and backend media URLs through the build and runtime environment.

On the staging host, set `SIT_STAGING_HOST`, `SIT_FRONTEND_PORT`, and `SIT_BACKEND_PORT` to the assigned values, then run from the repository root.

```bash
./staging-scripts/deploy-staging.sh "$SIT_STAGING_HOST" \
  "$SIT_FRONTEND_PORT" "$SIT_BACKEND_PORT"
```

The launcher reports success after both apps respond. If startup fails, inspect `backend_staging.log` and `frontend_staging.log`. Verify an existing uploaded file before signing off.

Run `./staging-scripts/stop-staging.sh` to stop the tracked apps. SeaweedFS remains available for separate maintenance. [Staging backup procedure](guidelines.md#back-up-staging)

### 12.2 Production Build and Process Management

Before a production schema change, capture and test a backup, review `prisma db push` and the applicable SQL updates on a restored copy, and schedule the restart. Run schema synchronization and approved SQL updates against the live database during the maintenance window. Preserve the deployed media directory and current media URLs.

With PM2 installed and the environment files provisioned, run the following in the indicated directories.

**Backend** · `university_backend/`

```bash
npm ci
npx prisma generate
npm run build
NODE_ENV=production pm2 start dist/src/main.js --name sit-backend
```

Start the backend from `university_backend/` so it resolves `.env` and `uploads/` relative to that directory. The current build emits `dist/src/main.js`.

**Frontend** · `university_frontend/`

Set `NEXT_PUBLIC_API_URL` to the public HTTPS API URL ending in `/api` before building.

```bash
npm ci
npm run build
cp -r public .next/standalone/
cp -r .next/static .next/standalone/.next/
HOSTNAME=127.0.0.1 PORT=3000 pm2 start .next/standalone/server.js --name sit-frontend
```

These paths are for the standard checkout layout. If the build creates a nested standalone directory, copy the assets beside the emitted `server.js` as the staging script does. Configure PM2 startup for the deployment account and save the process list after both applications pass health checks.

### 12.3 Nginx Reverse Proxy Example

Replace the example hostnames with the domains assigned to the deployment. The example shows HTTP upstream routing. Configure TLS termination and HTTP-to-HTTPS redirects before exposing the services publicly. Limit direct access to the app, storage, and monitoring ports at the host firewall.


```nginx
# Public University Portal (Frontend)
server {
    listen 80;
    server_name sit.example.edu www.sit.example.edu;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}

# API & Media Uploads (Backend)
server {
    listen 80;
    server_name api.sit.example.edu;

    client_max_body_size 55M;

    location / {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

---

## 13. Admin Dashboard & Operations Guide

### 13.1 Accessing the Admin CMS

1. Visit `/admin/login` on the deployed frontend or `http://localhost:3000/admin/login` locally.
2. Use the account provisioned for you. The primary account is synchronized from `ADMIN_EMAIL` and `ADMIN_PASSWORD` each time the backend starts. Update the deployed secret when rotating that password.
3. The frontend stores the bearer token in browser local storage. The token expires after seven days. Rotate `JWT_SECRET` when existing sessions need to be invalidated, and coordinate the resulting sign-in for staff.

### 13.2 Key Administrative Workflows

#### 1. Managing Student Applications
- Navigate to **Applications** in the sidebar.
- Filter by status (`PENDING`, `REVIEWED`, `ACCEPTED`, `REJECTED`) or search by applicant name/program.
- Open the application record to inspect qualifications, GPA, submitted documents, and the personal statement.
- Update application status and leave internal committee review notes.

#### 2. Publishing News & Campus Events
- Navigate to **News** or **Events**.
- Open the new article or event form.
- Fill in titles, summaries, and article content for English, Lao, and Chinese as available.
- Upload feature images directly via the media picker.
- Save the record with its published setting enabled, then check the public page.

#### 3. Updating Academic Programs & Departments
- Navigate to **Departments** or **Programs**.
- Manage curriculum requirements, program directors, career placement statistics, and core focus area tags.
- Re-order items using the `order` priority field.

#### 4. Updating Admissions Timelines & Downloadable Forms
- Navigate to **Admissions** -> **Timelines** or **How to Apply Materials**.
- Create intake cycles (e.g., "Fall 2026", "Spring 2027") with opening and deadline dates.
- Upload application forms and brochures (PDF) with custom download badges.

---

## 14. Maintenance, Backups & Disaster Recovery

### 14.1 Database Backups and Restore

Store backup files in encrypted, access-controlled storage. Admissions and inquiry records contain personal data. Configure PostgreSQL connection services and credentials through the deployment secret store. In the following example, `sit-backup` points to the source and `sit-restore-test` to a separate empty database.

```bash
backup_file="sit_backup_$(date +%Y%m%d_%H%M%S).dump"
pg_dump --dbname='service=sit-backup' --format=custom --file="$backup_file"
pg_restore --dbname='service=sit-restore-test' --exit-on-error --no-owner "$backup_file"
```

Verify that staff accounts, CMS records, submissions, and media references are present in the restore. Keep the backup timestamp and the tested restore steps with the handover.

### 14.2 Media Storage Backup

- Capture a consistent backup of the active SeaweedFS storage and its metadata while writes are paused. Staging and the current local development stack each use a combined volume. The legacy split stack uses separate master, volume, and filer volumes.
- Back up the deployed `university_backend/uploads/` directory for files written through the local fallback. Keep the media backup aligned with the PostgreSQL backup.
- After restoring, verify representative CMS images, galleries, and admissions PDFs. Check stored URLs if the frontend or backend hostname changed. Handle any existing applicant attachments as restricted data.

### 14.3 Common Troubleshooting & Solutions

| Symptom / Error | Cause | Resolution |
| :--- | :--- | :--- |
| **`PrismaClientInitializationError`** | Invalid `DATABASE_URL` or network timeout to PostgreSQL | Verify database host is reachable; ensure SSL mode (`?sslmode=require`) is specified if using cloud Postgres. |
| **Images show broken / 404** | Backend media URL mismatch or storage unavailable | Check `S3_PUBLIC_URL`, `BACKEND_PUBLIC_URL`, backend logs, and the `/uploads/:filename` response. |
| **CORS error on API requests** | Frontend origin not accepted by backend | Check `app.enableCors()` in `main.ts`. By default it allows all origins (`origin: true`). |
| **`UnauthorizedException` on Admin** | JWT token expired or missing `Authorization` header | Log out and log back in at `/admin/login` to obtain a fresh token. |
| **Email notifications not arriving** | Missing or invalid `RESEND_API_KEY` | Provide a valid Resend API key in `university_backend/.env` and verify sending domain at resend.com. |

---

## 15. Client Handover Checklist

### 15.1 Verified Locally on 1 December 2026

- [x] Both production builds completed, and 57 backend unit tests and one backend end-to-end test passed.
- [x] A fresh PostgreSQL database accepted the Prisma schema, sample seed, and Chinese translation SQL.
- [x] API smoke checks passed for admin login, protected submission lists, local upload and retrieval, both admissions submissions, and staff status updates. Tests used synthetic data and mock email delivery.
- [x] The standalone frontend served pages, styles, metrics, and a bundled admissions PDF.
- [ ] Lint is open. The frontend reported 247 errors. The backend reported 1,992 errors and 32 warnings.

To repeat the backend checks, run `npm test -- --runInBand` and `npm run test:e2e -- --runInBand` from `university_backend/`. Set `DATABASE_URL` explicitly to the disposable database before running the end-to-end suite. Its startup synchronizes the primary admin account.

### 15.2 Local Restore and Launcher Review on 3 December 2026

- [x] The supplied PostgreSQL dump restored all 28 public tables. Of 38 unique upload paths, 31 matched the media archives and seven were missing. [Backup audit](guidelines.md#results-for-the-supplied-backup-set)
- [x] A local Linux Docker restore served the homepage video from SeaweedFS. Frontend and backend readiness checks passed.
- [x] All six relocated scripts passed simulated launch or shutdown checks from outside the repository root.
- [ ] Verify startup and shutdown on a native Windows device.

### 15.3 Receiving Team Sign-off

- [ ] Confirm ownership or delegated access for the GitHub repository, deployment host, DNS and TLS, PostgreSQL, SeaweedFS, Resend, and admissions mailbox.
- [ ] Record the deployed commit, frontend and API URLs, service commands, secret references, and operational contacts.
- [ ] Restore the production database and media backups into a separate environment. Verify existing CMS content, media, and submission records.
- [ ] Provision receiving admin accounts and rotate the deployed JWT secret and any shared or default credentials.
- [ ] Protect applicant attachments and review access to existing documents before enabling live attachment collection.
- [ ] Verify deployed public navigation, English/Lao/Chinese switching, representative CMS edits, existing media, and SeaweedFS uploads.
- [ ] Submit a synthetic application and inquiry in the receiving environment. Check both in the CMS, verify Resend delivery to the submitter and staff mailbox, and check that the messages show the approved institution name and contact details.
- [ ] Confirm restart, HTTP readiness, and recovery on the deployment host. Record who accepted the handoff and when.

---

*Documentation prepared for Sengsavanh Institute of Technology (SIT) — All Rights Reserved.*
