output "repository_urls" {
  description = "Map of repo name => repository URL."
  value       = { for name, repo in aws_ecr_repository.app : name => repo.repository_url }
}
