output "qwen_api_key" {
  description = "vLLM API key for machine-to-machine (OpenAI-compatible) access"
  value       = random_password.qwen_api_key.result
  sensitive   = true
}
