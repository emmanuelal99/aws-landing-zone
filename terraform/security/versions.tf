terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Used for one short wait after delegating GuardDuty and Access Analyzer
    # to the Security account (security_services.tf).
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}
