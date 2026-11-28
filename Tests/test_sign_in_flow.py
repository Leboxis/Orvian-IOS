"""Contracts ensuring token sign-in keeps TokenSetupView mounted and supports account fallbacks."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


def source(path):
    return (ROOT / path).read_text(encoding="utf-8")


class SignInFlowContractTests(unittest.TestCase):
    def test_sign_in_does_not_switch_to_bootstrapping_and_unmount_setup_view(self):
        session = source("Orvian/Core/Auth/SessionStore.swift")
        sign_in = session[session.index("    func signIn("):session.index("    func signOut(")]
        self.assertNotIn("phase = .bootstrapping", sign_in)
        self.assertIn("isSigningIn = true", sign_in)
        self.assertIn("defer { isSigningIn = false }", sign_in)
        self.assertIn("phase = .signedIn", sign_in)

        unauthorized = session[session.index("    func handleUnauthorized("):session.index("    private func clearSession(")]
        self.assertIn("!isSigningIn", unauthorized)

        reload = session[session.index("    func reloadDrives()"):session.index("    // MARK: - Internes")]
        self.assertIn("service.accessibleDrives()", reload)

    def test_token_setup_keeps_field_visible_and_disabled_while_connecting(self):
        setup = source("Orvian/Features/Onboarding/TokenSetupView.swift")
        self.assertIn(".disabled(isWorking)", setup)
        self.assertIn("errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription", setup)

    def test_accounts_and_drive_discovery_try_account_then_accounts_then_direct_drive(self):
        endpoints = source("Orvian/Core/API/Endpoints.swift")
        self.assertIn('Endpoint(path: "/1/account")', endpoints)
        self.assertIn('Endpoint(path: "/1/accounts")', endpoints)
        self.assertIn("static var accessibleDrives: Endpoint", endpoints)

        discovery = source("Orvian/Core/API/KDriveService+Accounts.swift")
        self.assertIn("[Endpoint.accounts, Endpoint.organizationAccounts]", discovery)
        self.assertIn("self.accessibleDrives()", discovery)
        self.assertIn("isUnauthorized == true", discovery)


if __name__ == "__main__":
    unittest.main()
