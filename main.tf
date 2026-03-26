provider "aws" {
  region = var.region
}

# ---------------------------
# S3 Bucket
# ---------------------------
resource "aws_s3_bucket" "logs" {
  bucket = "${var.project_name}-bucket"
}

# ---------------------------
# KMS Key
# ---------------------------
resource "aws_kms_key" "logs_key" {
  description = "KMS key for S3 encryption"
}

# ---------------------------
# IAM Role for Firehose
# ---------------------------
resource "aws_iam_role" "firehose_role" {
  name = "${var.project_name}-firehose-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "firehose.amazonaws.com"
      }
    }]
  })
}

# ---------------------------
# IAM Role for CloudWatch Logs → Firehose (NEW FIX)
# ---------------------------
resource "aws_iam_role" "cloudwatch_role" {
  name = "${var.project_name}-cloudwatch-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "logs.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

# ---------------------------
# Firehose Policy
# ---------------------------
resource "aws_iam_role_policy" "firehose_policy" {
  role = aws_iam_role.firehose_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetBucketLocation",
          "s3:ListBucket"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "lambda:InvokeFunction"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetTable",
          "glue:GetTableVersion",
          "glue:GetTableVersions"
        ]
        Resource = "*"
      }
    ]
  })
}

# ---------------------------
# CloudWatch Policy (NEW FIX)
# ---------------------------
resource "aws_iam_role_policy" "cloudwatch_policy" {
  name = "${var.project_name}-cloudwatch-policy"
  role = aws_iam_role.cloudwatch_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "firehose:PutRecord",
        "firehose:PutRecordBatch"
      ]
      Resource = aws_kinesis_firehose_delivery_stream.logs.arn
    }]
  })
}

# ---------------------------
# IAM Role for Lambda
# ---------------------------
resource "aws_iam_role" "lambda_role" {
  name = "${var.project_name}-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# ---------------------------
# Lambda Function
# ---------------------------
resource "aws_lambda_function" "transform" {
  filename         = "lambda.zip"
  function_name    = "${var.project_name}-transform"
  role             = aws_iam_role.lambda_role.arn
  handler          = "transform.lambda_handler"
  runtime          = "python3.9"
  source_code_hash = filebase64sha256("lambda.zip")
}

# ---------------------------
# Glue Database
# ---------------------------
resource "aws_glue_catalog_database" "logs_db" {
  name = "taiwo_logs_db"
}

# ---------------------------
# Glue Table
# ---------------------------
resource "aws_glue_catalog_table" "logs_table" {
  name          = "logs_table"
  database_name = aws_glue_catalog_database.logs_db.name

  table_type = "EXTERNAL_TABLE"

  parameters = {
    classification = "json"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.logs.bucket}/data/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"

    ser_de_info {
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"
    }

    columns {
      name = "message"
      type = "string"
    }

    columns {
      name = "timestamp"
      type = "string"
    }
  }
}

# ---------------------------
# Firehose (Parquet Enabled)
# ---------------------------
resource "aws_kinesis_firehose_delivery_stream" "logs" {
  name        = "${var.project_name}-firehose"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn   = aws_iam_role.firehose_role.arn
    bucket_arn = aws_s3_bucket.logs.arn

    prefix              = "data/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"
    error_output_prefix = "errors/"

    buffering_interval = 60
    buffering_size     = 64

    compression_format = "UNCOMPRESSED"

    processing_configuration {
      enabled = true

      processors {
        type = "Lambda"

        parameters {
          parameter_name  = "LambdaArn"
          parameter_value = aws_lambda_function.transform.arn
        }
      }
    }

    data_format_conversion_configuration {
      enabled = true

      input_format_configuration {
        deserializer {
          open_x_json_ser_de {}
        }
      }

      output_format_configuration {
        serializer {
          parquet_ser_de {
            compression = "SNAPPY"
          }
        }
      }

      schema_configuration {
        role_arn      = aws_iam_role.firehose_role.arn
        database_name = aws_glue_catalog_database.logs_db.name
        table_name    = aws_glue_catalog_table.logs_table.name
        region        = var.region
      }
    }
  }
}

# ---------------------------
# CloudWatch Log Group
# ---------------------------
resource "aws_cloudwatch_log_group" "example" {
  name = "/aws/demo/logs"
}

# ---------------------------
# CloudWatch → Firehose (FIXED)
# ---------------------------
resource "aws_cloudwatch_log_subscription_filter" "logs_to_firehose" {
  name            = "logs-to-firehose"
  log_group_name  = aws_cloudwatch_log_group.example.name
  filter_pattern  = ""
  destination_arn = aws_kinesis_firehose_delivery_stream.logs.arn
  role_arn        = aws_iam_role.cloudwatch_role.arn

  depends_on = [
    aws_kinesis_firehose_delivery_stream.logs,
    aws_iam_role_policy.cloudwatch_policy
  ]
}