output "s3_bucket_name" {
  value = aws_s3_bucket.logs.bucket
}

output "firehose_name" {
  value = aws_kinesis_firehose_delivery_stream.logs.name
}

output "lambda_function_name" {
  value = aws_lambda_function.transform.function_name
}

output "cloudwatch_log_group" {
  value = aws_cloudwatch_log_group.example.name
}