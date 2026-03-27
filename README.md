#  AWS Serverless Log Analytics Pipeline (Terraform)
![Terraform](https://img.shields.io/badge/Terraform-IaC-blueviolet)
![AWS](https://img.shields.io/badge/AWS-Cloud-orange)
![Lambda](https://img.shields.io/badge/AWS-Lambda-yellow)
![Firehose](https://img.shields.io/badge/Kinesis-Firehose-blue)
![S3](https://img.shields.io/badge/Amazon-S3-green)
![Athena](https://img.shields.io/badge/Amazon-Athena-purple)
![Glue](https://img.shields.io/badge/AWS-Glue-blue)
![Parquet](https://img.shields.io/badge/Data-Parquet-red)
![Status](https://img.shields.io/badge/Status-Production--Ready-success)


##  Overview
This project implements a **production-grade, serverless data pipeline** on AWS using Terraform. It streams logs from Amazon CloudWatch, processes them with Kinesis Data Firehose and AWS Lambda, converts them into **Parquet format (Snappy compression)**, and stores them in Amazon S3 for efficient querying with AWS Glue and Amazon Athena.
---

##  Tech Stack

###  Cloud Platform

* Amazon Web Services (AWS)

###  Infrastructure as Code

* Terraform

###  Data Ingestion & Streaming

* Amazon CloudWatch Logs
* Amazon Kinesis Data Firehose

###  Data Processing

* AWS Lambda (Python 3.9)

###  Storage

* Amazon S3 (Partitioned Data Lake)

###  Data Catalog & Query

* AWS Glue Data Catalog
* Amazon Athena (SQL-based analytics)

###  Data Format

* Apache Parquet (columnar format)
* Snappy Compression

###  Security

* AWS KMS (Key Management Service)
* IAM Roles & Policies (Least Privilege)
* S3 Bucket Policies (Encryption Enforcement)

###  Monitoring & Alerting

* Amazon CloudWatch Metrics & Alarms
* Amazon SNS (Notifications)

###  Development Tools

* VS Code
* Git & GitHub
* Git Bash / PowerShell

---

##  Architecture

CloudWatch Logs → Kinesis Firehose → Lambda → Parquet → S3 → Glue → Athena

---

##  Architecture Diagram

![Architecture](architecture-diagram.png)

---

##  Data Flow

1. Logs are generated in Amazon CloudWatch
2. Logs are streamed via subscription filter to Kinesis Firehose
3. Firehose invokes AWS Lambda for transformation
4. Data is converted to Parquet format using AWS Glue schema
5. Data is stored in Amazon S3 in partitioned format (year/month/day)
6. AWS Glue catalogs the schema
7. Amazon Athena enables SQL-based querying
8. Query results are stored in S3 (`athena-results/`)

---

##  Key Features

* ✅ Real-time log ingestion from CloudWatch
* ✅ Serverless data pipeline (no servers to manage)
* ✅ Lambda-based transformation (data cleaning / enrichment)
* ✅ Parquet format with Snappy compression (cost-efficient)
* ✅ Partitioned S3 storage for optimized queries
* ✅ Glue Data Catalog integration
* ✅ Athena SQL querying
* ✅ KMS encryption for secure data storage
* ✅ CloudWatch monitoring with SNS alerting

---

##  Security & Compliance

* Data encrypted using **AWS KMS**
* S3 bucket policy enforces **encrypted uploads only**
* IAM roles configured with **least privilege access**
* Secure data pipeline with restricted access controls

---

##  Example Query (Athena)

```sql
SELECT * FROM logs_table LIMIT 10;
```

---

##  Project Structure

```
aws-log-pipeline-terraform/
│
├── main.tf
├── variables.tf
├── outputs.tf
├── lambda/
│   └── transform.py
├── architecture-diagram.png
└── README.md
```

---

##  Deployment

```bash
terraform init
terraform apply
```

---

##  Testing the Pipeline

You can send test logs into CloudWatch:

```json
{
  "message": "Enterprise pipeline working",
  "timestamp": "2026-03-27"
}
```

Then verify:

* S3 → `data/year=.../month=.../day=.../`
* File format → `.parquet`
* Athena query returns results

---

## Monitoring

* CloudWatch Alarms monitor:

  * Firehose delivery failures
  * Lambda transformation errors
* SNS sends alerts for failures

---

## Project Highlights

* Built a **production-ready AWS data pipeline**
* Implemented Infrastructure as Code using Terraform
* Optimized storage using **Parquet + Snappy compression**
* Enabled cost-efficient analytics using Athena
* Integrated monitoring, alerting, and encryption for reliability and security

---

## Author

**Taiwo Justice Olorunlana**

---

## Conclusion

This project demonstrates how to design and deploy a **scalable, secure, and cost-efficient log analytics pipeline** on AWS using modern serverless technologies and Infrastructure as Code principles.
