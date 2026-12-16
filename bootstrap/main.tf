provider "aws" {
  region  = "eu-west-1"
  profile = "antigua"
}

resource "aws_s3_bucket" "tf_state" {
  bucket = "aws-3tier-tf-state-615226193347"
}

resource "aws_s3_bucket_versioning" "tf_state" {
  bucket = aws_s3_bucket.tf_state.id

  versioning_configuration {
    status = "Enabled"
  }

}

resource "aws_s3_bucket_public_access_block" "tf_state" {
  bucket                  = aws_s3_bucket.tf_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

}