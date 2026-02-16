terraform {
  backend "s3" {
    bucket         = "my-terraform-state-bucket-ad"
    key            = "test/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}