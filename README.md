# SmartPermit SL
## PostgreSQL Database Management System

**Limkokwing University of Creative Technology — Sierra Leone**

**Faculty:** Information and Communication Technology  
**Module:** DCOMP 114 — Database Systems  
**Related Module:** PROG211 — Object-Oriented Programming I  
**Project:** SmartPermit SL — Municipal Permit and Licence Management System  
**Database Management System:** PostgreSQL  
**Application:** Python and PyQt6  
**Academic Year:** 2026/2027

---

## 1. Project Overview

SmartPermit SL is an academic municipal permit and licence management system designed to demonstrate how a relational database can support structured administrative processes.

The system provides a central database for applicant registration, permit and licence applications, supporting evidence records, application reviews, decisions, authorization issuance, renewal and audit history.

The PostgreSQL backend supports a separate Python desktop application developed using PyQt6 for the Object-Oriented Programming I module.

This repository focuses on the **Database Systems component** of SmartPermit SL.

## 2. Problem Statement

Manual permit and licence administration can involve repeated data entry, inconsistent record management, difficulty tracking applications and limited accountability.

SmartPermit SL addresses these challenges by organizing information in a relational database with defined relationships, integrity constraints, controlled transactions and staff access permissions.

The project is an academic prototype and is not presented as an operational government service.

## 3. Project Objectives

The objectives are to:

1. Design and implement a relational PostgreSQL database.
2. Store applicants, application categories, applications and supporting records.
3. Establish primary-key and foreign-key relationships.
4. Apply database normalization and integrity constraints.
5. Demonstrate SQL queries, joins and aggregate operations.
6. Implement database views, indexes, functions, procedures and triggers.
7. Manage staff access through role-based permissions.
8. Record relevant administrative activities for accountability.
9. Integrate the database with the SmartPermit SL PyQt6 desktop application.

## 4. Technologies Used

| Technology | Purpose |
|---|---|
| PostgreSQL | Relational database management |
| SQL / PL/pgSQL | Queries, routines, procedures and triggers |
| Python | Application programming |
| PyQt6 | Desktop graphical interface |
| psycopg2 | PostgreSQL connectivity |
| pgAdmin / psql | Database inspection and administration |
| Git and GitHub | Version control and academic submission |

## 5. Database Architecture

The project uses a relational database organized under the `smartpermit` schema.

Its design separates applicant information, applications, authorization categories, evidence requirements, reviews, decisions, issuance records and administrative history.

The database uses keys and constraints to maintain consistency between related records.

### Physical Database Model

The physical model documents:

- Database tables and columns.
- Primary keys.
- Foreign keys.
- Relationships between tables.
- Data types.
- Relevant constraints.

The database physical model should be included in the repository's `physical-model/` directory.

## 6. Database Features

### Tables and Relationships

Relational tables store the core information used throughout the permit and licence lifecycle.

Primary keys uniquely identify records, while foreign keys maintain relationships between connected records.

### SQL Queries

SQL is used to retrieve and analyze database records, including filtered results, joined records, summaries and reports.

### Views

Database views provide reusable query definitions for reporting and controlled information retrieval.

### Indexes

Indexes support efficient searches and database access patterns.

### Stored Functions and Procedures

Protected database routines coordinate administrative operations and enforce application workflow conditions.

Authorization issuance is supported through a PostgreSQL stored procedure.

### Triggers

Triggers support database-level integrity and administrative workflow behavior.

### Database Security

The database uses individual staff identities and controlled access permissions.

The main staff responsibilities are:

| Role | Responsibility |
|---|---|
| Administrator | Authorized system oversight and management |
| Registration Clerk | Applicant registration, drafts and evidence preparation |
| Review Officer | Application review and authorized decisions |

PostgreSQL permissions and protected routines enforce operation-level restrictions.

### Audit History

The database maintains administrative activity information to support traceability and accountability.

## 7. SQL Scripts

The SQL directory contains the database implementation.

| Script | Purpose |
|---|---|
| `00_schema.sql` | Database schema and table definitions |
| `01_indexes.sql` | Database indexes |
| `02_functions.sql` | PostgreSQL functions |
| `03_guards_and_audit.sql` | Workflow guards and auditing |
| `03a_staff_identity.sql` | Protected staff identity support |
| `04_issue_procedure.sql` | Authorization issuance procedure |
| `05_views.sql` | Database views |
| `06_seed_fictional.sql` | Fictional sample data |
| `07_workflow_routines.sql` | Application workflow routines |
| `07_queries_demo.sql` | Demonstration SQL queries |
| `08_crud_and_transaction_demo.sql` | CRUD and transaction demonstrations |
| `09_security_boundary.sql` | Database security boundaries |
| `10_staff_grants.sql` | Staff access permissions |
| `11_mandatory_evidence_*.sql` | Mandatory evidence-related SQL |
| `12_prepare_clerk_officer.sql` | Staff preparation support |
| `13_enable_clerk_officer.sql` | Staff enablement support |

Additional scripts should be used according to their documented dependencies and intended purpose.

**Important:** This table describes the repository inventory. It does not establish that every script should be executed in filename order.

## 8. Installation and Setup

### Prerequisites

- PostgreSQL installed.
- pgAdmin or psql available.
- Authorized database administrator access.
- A compatible Python environment for the related desktop application.

### Database Setup

1. Obtain the project repository.
2. Read the SQL directory's installation instructions.
3. Create or select the intended local development database.
4. Execute the required schema and supporting scripts in the documented dependency order.
5. Configure the required database roles and staff identities using the authorized setup procedure.
6. Load fictional sample data where appropriate.
7. Verify that required database objects exist.
8. Run the supplied database tests.
9. Connect the PyQt6 application using an authorized individual staff account.

Example repository download:

```bash
git clone https://github.com/USERNAME/smartpermit-sl-database.git
cd smartpermit-sl-database
```

Replace `USERNAME` with the actual GitHub account name.

**Do not rerun initialization, role-creation, grant or sample-data scripts against an existing working database without reviewing their effects.**

Database passwords and other secrets must be configured securely and must not be committed to GitHub.

## 9. Sample Data

The project includes fictional sample data to demonstrate database operations without using real citizens' private information.

The sample-data script is:

`06_seed_fictional.sql`

Sample records should be used only in an appropriately configured development or testing database.

## 10. SQL Queries and Demonstrations

The repository includes SQL demonstrations for inspecting the database and exercising supported operations.

Relevant files include:

- `07_queries_demo.sql`
- `08_crud_and_transaction_demo.sql`

These examples support the Database Systems module by demonstrating relational querying and transactional behavior.

Some demonstrations may modify database records and must therefore be executed only in an appropriate test environment.

## 11. Database Testing

Testing is an important part of the project because it helps evaluate database correctness, integrity and security.

The database-specific testing evidence should cover:

- Table and constraint verification.
- Primary-key and foreign-key relationships.
- SQL query execution.
- Views and indexes.
- Stored functions and procedures.
- Triggers and audit behavior.
- Authorized and unauthorized database operations.
- Transaction handling.

### Application Automated Testing

The latest recorded SmartPermit SL application test results were:

| Framework | Result |
|---|---|
| unittest | 149 tests passed |
| pytest | 149 tests passed |
| Additional pytest subtests | 14 passed |
| Failed tests | 0 |

These results demonstrate successful execution of the available automated application tests. They should not be interpreted as independent proof that every live PostgreSQL workflow or staff permission has passed end-to-end testing.

Separate database-specific results and screenshots should be provided in the repository's testing documentation.

## 12. Screenshots and Documentation

The repository should include clearly labelled screenshots showing actual PostgreSQL objects and execution results.

Recommended evidence includes:

1. Database tables.
2. Physical database model.
3. Table relationships and constraints.
4. SQL queries and outputs.
5. Views.
6. Indexes.
7. Stored procedures and functions.
8. Triggers.
9. Staff permissions.
10. Database test results.

Screenshots should come from the actual project environment and should not expose passwords, private credentials or sensitive personal information.

## 13. Integration with the OOP 1 Application

SmartPermit SL's PostgreSQL database supports the Python and PyQt6 desktop application developed for PROG211.

The desktop application provides interfaces for staff to register applicants, create applications, manage evidence metadata, submit applications, perform authorized reviews and view reports.

Python repositories communicate with PostgreSQL through psycopg2. Protected database routines enforce business rules, access permissions and valid workflow transitions.

This separation allows the OOP 1 application to focus on user interaction while PostgreSQL handles persistent data and database-level controls.

## 14. Challenges and Solutions

### Maintaining Data Integrity

Relationships and constraints were used to reduce inconsistent or invalid records.

### Role-Based Access Control

Individual staff identities, database permissions and protected routines were introduced to restrict sensitive operations.

### Application Workflow Management

Database routines and guards help control application status changes and prevent unauthorized transitions.

### Integrating Python and PostgreSQL

The project uses service and repository components to keep database operations separate from the graphical interface.

### Testing and Verification

Automated regression testing was used during development. Live database acceptance remains a distinct verification activity and must be documented from actual execution.

## 15. Digital Public Goods Considerations

SmartPermit SL explores software design principles relevant to responsible digital public services, including reusable architecture, privacy, security and accountability.

This academic project does not claim official Digital Public Goods Alliance recognition or certification.

## 16. Academic Purpose and Data Privacy

This project was developed for academic demonstration at Limkokwing University of Creative Technology, Sierra Leone.

Use fictional records for demonstrations. Do not publish live credentials, private applicant details or confidential administrative records.

## 17. Conclusion

SmartPermit SL demonstrates the application of relational database concepts to a practical municipal permit and licence management scenario.

The PostgreSQL backend combines structured tables, relationships, SQL queries, views, indexes, protected routines, transactions, triggers and staff permissions.

It also provides the database foundation for the related PyQt6 application, demonstrating how database design and object-oriented application development can work together.

---

**Institution:** Limkokwing University of Creative Technology, Sierra Leone  
**Module:** DCOMP 114 — Database Systems  
**Project:** SmartPermit SL  
**Academic Year:** 2026/2027

**Note:** This repository is for educational and demonstration purposes.