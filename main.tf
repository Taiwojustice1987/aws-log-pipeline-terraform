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
# S3 Encryption (KMS)
# ---------------------------
resource "aws_s3_bucket_server_side_encryption_configuration" "logs_encryption" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.logs_key.arn
      sse_algorithm     = "aws:kms"
    }
  }
}

# ---------------------------
# S3 Bucket Policy (STRICT)
# ---------------------------
resource "aws_s3_bucket_policy" "logs_policy" {
  bucket = aws_s3_bucket.logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Allow Firehose
      {
        Sid = "AllowFirehoseWrite"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.firehose_role.arn
        }
        Action = "s3:PutObject"
        Resource = "${aws_s3_bucket.logs.arn}/*"
      },

      # Deny unencrypted uploads
      {
        Sid = "DenyUnEncryptedObjectUploads"
        Effect = "Deny"
        Principal = "*"
        Action = "s3:PutObject"
        Resource = "${aws_s3_bucket.logs.arn}/*"
        Condition = {
          StringNotEquals = {
            "s3:x-amz-server-side-encryption" = "aws:kms"
          }
        }
      }
    ]
  })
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
# IAM Role for CloudWatch Logs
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
        Action = "lambda:InvokeFunction"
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
# CloudWatch Policy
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
# Lambda Role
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
    location = "s3://${aws_s3_bucket.logs.bucket}/data/"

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
# Firehose (Enterprise)
# ---------------------------
resource "aws_kinesis_firehose_delivery_stream" "logs" {
  name        = "${var.project_name}-firehose"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn   = aws_iam_role.firehose_role.arn
    bucket_arn = aws_s3_bucket.logs.arn

    kms_key_arn = aws_kms_key.logs_key.arn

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
# Subscription Filter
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

# ---------------------------
# SNS Topic (Alerts)
# ---------------------------
resource "aws_sns_topic" "alerts" {
  name = "pipeline-alerts"
}

# ---------------------------
# Firehose Alarm
# ---------------------------
resource "aws_cloudwatch_metric_alarm" "firehose_delivery_failed" {
  alarm_name          = "firehose-delivery-failed"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "DeliveryToS3.Failed"
  namespace           = "AWS/Firehose"
  period              = 60
  statistic           = "Sum"
  threshold           = 0

  alarm_actions = [aws_sns_topic.alerts.arn]

  dimensions = {
    DeliveryStreamName = aws_kinesis_firehose_delivery_stream.logs.name
  }
}

# ---------------------------
# Lambda Alarm
# ---------------------------
resource "aws_cloudwatch_metric_alarm" "lambda_transform_failed" {
  alarm_name          = "lambda-transform-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 60
  statistic           = "Sum"
  threshold           = 0

  alarm_actions = [aws_sns_topic.alerts.arn]

  dimensions = {
    FunctionName = aws_lambda_function.transform.function_name
  }
}