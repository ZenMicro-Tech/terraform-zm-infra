terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = "~> 2.0"
    }
  }
  required_version = ">= 1.2.0"
}

provider "azurerm" {
  subscription_id = "0e23d57c-8c9c-4943-b282-1dab6fe6c1e3"
  features {}
}

provider "aws" {
  region = "us-east-1"
}
