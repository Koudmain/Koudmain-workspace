SHELL := /bin/bash

# Docker-compose executable
DC=docker compose

# Environment file
ENV_FILE=.env

# Review's environment file
REVIEW_ENV_FILE=.env.review

# Second, isolated stack to test a branch under review (KDM-221): own containers, DB, redis and ports.
# .env.review only overrides .env (worktree paths, host ports); the shell var wins over env files.
REVIEW_PROJECT=koudmain-review
REVIEW_DC=CONTAINER_PREFIX=$(REVIEW_PROJECT) $(DC) -p $(REVIEW_PROJECT) --env-file $(ENV_FILE) --env-file $(REVIEW_ENV_FILE)

# Get local IP for Expo
LOCAL_IP := $(shell ip route get 1.1.1.1 | sed -n 's/.*src \([0-9.]*\).*/\1/p')

# Export for docker-compose to use in build args
export REACT_NATIVE_PACKAGER_HOSTNAME := $(LOCAL_IP)

# Colors for Terminal
BLUE   := $(shell tput -Txterm setaf 4)
GREEN  := $(shell tput -Txterm setaf 2)
YELLOW := $(shell tput -Txterm setaf 3)
RESET  := $(shell tput -Txterm sgr0)

help:
	@echo "${BLUE}Koudmain - Docker Development Environment${RESET}"
	@echo "-------------------------------------------------------"
	@echo "${YELLOW}Usage:${RESET} make <command>"
	@echo ""
	@echo "${BLUE}General Commands:${RESET}"
	@echo "  ${GREEN}up${RESET}                     Start all services in background"
	@echo "  ${GREEN}down${RESET}                   Stop and remove all containers"
	@echo "  ${GREEN}build${RESET}                  Build or rebuild all images"
	@echo "  ${GREEN}logs${RESET}                   View real-time output from all containers"
	@echo ""
	@echo "${BLUE}Specific Services:${RESET}"
	@echo "  ${GREEN}backend${RESET}                Start backend and database"
	@echo "  ${GREEN}web${RESET}                    Start web frontend + backend"
	@echo "  ${GREEN}mobile${RESET}                 Start mobile apps (worker & client) + backend"
	@echo "  ${GREEN}mobile-worker${RESET}          Start mobile worker app + backend"
	@echo "  ${GREEN}mobile-employer${RESET}        Start mobile employer app + backend"
	@echo "  ${GREEN}db-test${RESET}                Start the test database only"
	@echo "  ${GREEN}db-reset${RESET}               Wipe and recreate the database (Confirmation required)"
	@echo ""
	@echo "${BLUE}Management & Git:${RESET}"
	@echo "  ${GREEN}pull-all${RESET}               Update all repositories (git pull)"
	@echo "  ${GREEN}main-all${RESET}               Switch all repositories to 'main' branch"
	@echo "  ${GREEN}configure-pre-commit${RESET}   Install pre-commit hooks everywhere"
	@echo ""
	@echo "${BLUE}Review stack (worktrees + .env.review, see README):${RESET}"
	@echo "  ${GREEN}review-sync${RESET}            Put the review worktrees on the latest commit of their branch"
	@echo "  ${GREEN}review-backend${RESET}         Start backend + worker + DB + redis of the reviewed branch"
	@echo "  ${GREEN}review-web${RESET}             Same + web frontend"
	@echo "  ${GREEN}review-mobile${RESET}          Same + both mobile apps"
	@echo "  ${GREEN}review-mobile-worker${RESET}   Same + mobile worker app"
	@echo "  ${GREEN}review-mobile-employer${RESET} Same + mobile employer app"
	@echo "  ${GREEN}review-migrate${RESET}         Run migrations on the review database"
	@echo "  ${GREEN}review-seed${RESET}            Run seeders on the review database"
	@echo "  ${GREEN}review-test${RESET}            Run backend unit + e2e tests (starts db-test)"
	@echo "  ${GREEN}review-logs${RESET}            Follow logs of every review service"
	@echo "  ${GREEN}review-down${RESET}            Stop the review stack (its DB is kept)"
	@echo "  ${GREEN}review-reset${RESET}           Stop the review stack and delete its DB, test DB and redis data"
	@echo ""
	@echo "${BLUE}Logs (Specific):${RESET}"
	@echo "  ${YELLOW}logs-backend, logs-web, logs-mobile, logs-db, logs-redis...${RESET}"
	@echo "-------------------------------------------------------"

all: help

# --- General Commands ---
up:
	$(DC) up -d

down:
	$(DC) down

build:
	$(DC) build

# --- Logs ---

logs:
	$(DC) logs -f

logs-mobile-employer:
	$(DC) logs -f mobile-employer

logs-mobile-worker:
	$(DC) logs -f mobile-worker

logs-backend:
	$(DC) logs -f backend

logs-worker-go:
	$(DC) logs -f worker

logs-web:
	$(DC) logs -f frontend

logs-db:
	$(DC) logs -f db

logs-redis:
	$(DC) logs -f redis

logs-test-db:
	$(DC) logs -f db-test

# --- Specific Commands ---

# Start only the backend (DB will start automatically due to depends_on)
backend:
	$(DC) up -d backend

# Start the web frontend and the backend
web:
	$(DC) up -d frontend

# Start the mobile applications and the backend
mobile:
	$(DC) up -d mobile-employer mobile-worker

# Start the mobile worker application and the backend
mobile-worker:
	$(DC) up -d mobile-worker

# Start the mobile employer application and the backend
mobile-employer:
	$(DC) up -d mobile-employer

db-test:
	$(DC) up -d db-test

# --- Management commands ---

pull-all:
	@echo "Reading .env and updating repositories..."
	@while IFS='=' read -r key value; do \
		if [[ "$$key" == *PATH_FOLDER ]] && [[ "$$key" != WORKDIR* ]]; then \
			clean_path=$$(echo "$$value" | tr -d "'" | tr -d '"' | tr -d '\r'); \
			git -C "$$clean_path" pull; \
		fi \
	done < $(ENV_FILE)

main-all:
	@echo "Reading .env and switching repositories to main branch..."
	@while IFS='=' read -r key value; do \
		if [[ "$$key" == *PATH_FOLDER ]] && [[ "$$key" != WORKDIR* ]]; then \
			clean_path=$$(echo "$$value" | tr -d "'" | tr -d '"' | tr -d '\r'); \
			echo "-> Checking out main in $$clean_path"; \
			git -C "$$clean_path" checkout main || exit 1; \
		fi \
	done < $(ENV_FILE)

configure-pre-commit:
	@echo "Reading .env and configuring pre-commit in all repositories..."
	@while IFS='=' read -r key value; do \
		if [[ "$$key" == *PATH_FOLDER ]] && [[ "$$key" != WORKDIR* ]]; then \
			clean_path=$$(echo "$$value" | tr -d "'" | tr -d '"' | tr -d '\r'); \
			cd $$clean_path; \
			pre-commit install; \
			echo "Installed in $$clean_path"; \
		fi \
	done < $(ENV_FILE)

# --- Review stack ---

# Every review-* start syncs the worktrees first (branches set in .env.review)
review-sync:
	@./scripts/review-sync.sh $(ENV_FILE) $(REVIEW_ENV_FILE)

# backend depends_on worker, db and redis: they start with it
review-backend: review-sync
	$(REVIEW_DC) up -d --build -V backend

review-web: review-sync
	$(REVIEW_DC) up -d --build -V frontend

review-mobile: review-sync
	$(REVIEW_DC) up -d --build -V mobile-employer mobile-worker

review-mobile-worker: review-sync
	$(REVIEW_DC) up -d --build -V mobile-worker

review-mobile-employer: review-sync
	$(REVIEW_DC) up -d --build -V mobile-employer

# Use these, not the backend's npm db:* scripts: those target the main stack's koudmain-backend container
review-migrate:
	$(REVIEW_DC) exec backend npx sequelize-cli db:migrate

review-seed:
	$(REVIEW_DC) exec backend npx sequelize-cli db:seed:all

# Same steps as the CI: unit tests, then e2e tests on a migrated + seeded db-test
review-test:
	$(REVIEW_DC) up -d --wait db-test
	$(REVIEW_DC) exec backend npx sequelize-cli db:migrate --env test
	$(REVIEW_DC) exec backend npx sequelize-cli db:seed:all --env test
	$(REVIEW_DC) exec backend npx jest --config ./test/jest.unit.js
	$(REVIEW_DC) exec backend npx jest --config ./test/jest-e2e.json

review-logs:
	$(REVIEW_DC) logs -f

review-logs-mobile-employer:
	$(REVIEW_DC) logs -f mobile-employer

review-logs-mobile-worker:
	$(REVIEW_DC) logs -f mobile-worker

review-down:
	$(REVIEW_DC) down

# Only the review project's volumes (koudmain-review_*): the usual stack's data is not touched
review-reset:
	@echo "${YELLOW}WARNING: This will DELETE the review stack's database, test database and redis data.${RESET}"
	@read -p "Are you sure you want to proceed? [y/N] " ans; \
	if [ "$$ans" = "y" ] || [ "$$ans" = "Y" ]; then \
		$(REVIEW_DC) down -v --remove-orphans; \
		echo "${GREEN}Review stack reset: run make review-backend, review-migrate and review-seed to start again.${RESET}"; \
	else \
		echo "${BLUE}Operation cancelled.${RESET}"; \
	fi



# --- Database Management ---

db-reset:
	@echo "${YELLOW}WARNING: This will DELETE the entire database and recreate the schema.${RESET}"
	@read -p "Are you sure you want to proceed? [y/N] " ans; \
	if [ "$$ans" = "y" ] || [ "$$ans" = "Y" ]; then \
		$(DC) exec backend sh -c "npx sequelize-cli db:drop && npx sequelize-cli db:create && npx sequelize-cli db:migrate"; \
		echo "${GREEN}Database has been reset successfully (empty schema).${RESET}"; \
	else \
		echo "${BLUE}Operation cancelled.${RESET}"; \
	fi

.PHONY: help all up down build logs backend web mobile db_test logs-db logs-redis pull-all main-all db-reset review-backend review-web review-mobile review-mobile-worker review-mobile-employer review-sync review-migrate review-seed review-test review-logs review-logs-mobile-employer review-logs-mobile-worker review-down review-reset
