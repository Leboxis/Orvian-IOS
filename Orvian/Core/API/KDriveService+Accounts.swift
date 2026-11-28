import Foundation

/// Comptes et drives : découverte et sélection.
extension KDriveService {
    func accounts() async throws -> [InfomaniakAccount] {
        try await accounts(at: .accounts)
    }

    func accounts(at endpoint: Endpoint) async throws -> [InfomaniakAccount] {
        try await api.get(DataResponse<[InfomaniakAccount]>.self, endpoint).data ?? []
    }

    func drives(accountId: Int) async throws -> [Drive] {
        try await api.get(DataResponse<[Drive]>.self, .drives(accountId: accountId)).data ?? []
    }

    func accessibleDrives() async throws -> [Drive] {
        try await api.get(DataResponse<[Drive]>.self, .accessibleDrives).data ?? []
    }

    /// Parcourt les comptes du token (`/1/account`, puis `/1/accounts` en repli)
    /// et renvoie le premier qui possède des drives. Si aucun compte n'aboutit,
    /// tente directement `GET /2/drive` sans `account_id`.
    func discoverDrives() async throws -> (accountId: Int, drives: [Drive]) {
        var lastError: Error = APIError.invalidResponse
        var seenAccountIds = Set<Int>()

        for endpoint in [Endpoint.accounts, Endpoint.organizationAccounts] {
            let accounts: [InfomaniakAccount]
            do {
                accounts = try await self.accounts(at: endpoint)
            } catch {
                if (error as? APIError)?.isUnauthorized == true { throw error }
                lastError = error
                continue
            }

            for account in accounts where seenAccountIds.insert(account.id).inserted {
                do {
                    let drives = try await self.drives(accountId: account.id)
                    if !drives.isEmpty {
                        return (account.id, drives)
                    }
                } catch {
                    if (error as? APIError)?.isUnauthorized == true { throw error }
                    lastError = error
                }
            }
        }

        do {
            let direct = try await self.accessibleDrives()
            if !direct.isEmpty {
                return (direct.first?.accountId ?? 0, direct)
            }
        } catch {
            if (error as? APIError)?.isUnauthorized == true { throw error }
            lastError = error
        }

        throw lastError
    }
}
