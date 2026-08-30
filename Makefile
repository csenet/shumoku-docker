# Shumoku Docker — convenience targets. Everything here is a thin wrapper over
# `docker compose`; you never have to use make.

.DEFAULT_GOAL := help
COMPOSE ?= docker compose

.PHONY: help
help: ## Show this help
	@grep -hE '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) \
	  | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

.PHONY: secret
secret: ## Generate the bootstrap administrator password (run once, before `up`)
	@./scripts/generate-admin-password.sh

.PHONY: up
up: ## Start Shumoku in the background
	$(COMPOSE) up -d

.PHONY: down
down: ## Stop and remove the container (data volume is kept)
	$(COMPOSE) down

.PHONY: restart
restart: ## Restart the container
	$(COMPOSE) restart

.PHONY: logs
logs: ## Follow the server logs
	$(COMPOSE) logs -f

.PHONY: ps
ps: ## Show container status and health
	$(COMPOSE) ps

.PHONY: pull
pull: ## Pull the image tag configured in .env
	$(COMPOSE) pull

.PHONY: update
update: ## Pull the configured image tag and recreate the container
	$(COMPOSE) pull
	$(COMPOSE) up -d

.PHONY: shell
shell: ## Open a shell inside the running container
	$(COMPOSE) exec shumoku sh

.PHONY: health
health: ## Query the health endpoint through the published port
	@curl -fsS "http://$${SHUMOKU_BIND:-127.0.0.1}:$${SHUMOKU_PORT:-8080}/api/health" && echo

.PHONY: backup
backup: ## Cold backup of the data volume into backups/
	@./scripts/backup.sh

.PHONY: config
config: ## Render the effective compose configuration
	$(COMPOSE) config

.PHONY: destroy
destroy: ## Stop and DELETE the data volume (irreversible)
	$(COMPOSE) down -v
