PYTHON ?= python3

.PHONY: test test-self check verify-package install-verify release-check package package-archive system-package package-check package-check-archive

test:
	$(PYTHON) tests/run_checks.py

test-self:
	$(PYTHON) tests/self_test.py

check: test test-self

verify-package:
	$(PYTHON) tests/verify_package.py

install-verify:
	./install.sh
	$(PYTHON) tests/verify_package.py

release-check:
	$(MAKE) check
	$(MAKE) install-verify
	$(MAKE) package-archive
	$(MAKE) package-check-archive

package: check
	$(MAKE) package-archive

package-archive:
	$(PYTHON) tools/package.py

system-package:
	$(PYTHON) tools/package.py --system-only

package-check: package
	$(MAKE) package-check-archive

package-check-archive:
	$(PYTHON) tools/package_check.py
