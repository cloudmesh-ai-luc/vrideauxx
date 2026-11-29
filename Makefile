.PHONY: check lint test

PYTHON ?= python

check: lint test
	@echo "Local application checks passed."
	@echo "Full container and security checks run in GitHub Actions."

lint:
	$(PYTHON) -m ruff check project/main.py project/test_main.py project/verify_ci.py

test:
	$(PYTHON) -m pytest -q project/test_main.py
