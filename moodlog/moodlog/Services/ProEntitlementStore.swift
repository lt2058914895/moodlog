//
//  ProEntitlementStore.swift
//  moodlog
//
//  StoreKit 2 ownership and one-time Pro purchase state.
//

import Foundation
import StoreKit

@MainActor
final class ProEntitlementStore: ObservableObject {
    static let shared = ProEntitlementStore()
    static let lifetimeProductID = "lt.moodlog.pro.lifetime"

    @Published private(set) var product: Product?
    @Published private(set) var isPro = false
    @Published private(set) var isLoading = true
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published var lastError: String?

    private var transactionUpdatesTask: Task<Void, Never>?

    private init() {
        transactionUpdatesTask = Task { [weak self] in
            await self?.listenForTransactions()
        }
        Task { [weak self] in
            await self?.refreshEntitlement()
            await self?.loadProduct()
        }
    }

    deinit {
        transactionUpdatesTask?.cancel()
    }

    var displayPrice: String {
        product?.displayPrice ?? L.localized("pro.price_fallback")
    }

    func loadProduct() async {
        do {
            product = try await Product.products(for: [Self.lifetimeProductID]).first
        } catch {
            product = nil
            lastError = String(
                format: L.localized("pro.product_load_failed"),
                error.localizedDescription
            )
        }
        isLoading = false
    }

    func purchase() async {
        guard !isPurchasing else { return }
        lastError = nil

        if product == nil {
            await loadProduct()
        }
        guard let product else {
            lastError = L.localized("pro.product_unavailable")
            return
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try verified(verification)
                await refreshEntitlement()
                await transaction.finish()
            case .pending:
                lastError = L.localized("pro.purchase_pending")
            case .userCancelled:
                break
            @unknown default:
                lastError = L.localized("pro.purchase_failed_generic")
            }
        } catch {
            lastError = String(format: L.localized("pro.purchase_failed"), error.localizedDescription)
        }
    }

    func restorePurchases() async {
        guard !isPurchasing, !isRestoring else { return }
        lastError = nil
        isRestoring = true
        defer { isRestoring = false }

        do {
            try await AppStore.sync()
            await refreshEntitlement()
            if !isPro {
                lastError = L.localized("pro.restore_none")
            }
        } catch {
            lastError = String(format: L.localized("pro.restore_failed"), error.localizedDescription)
        }
    }

    func refreshEntitlement() async {
        var ownsLifetimePro = false

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == Self.lifetimeProductID,
               transaction.revocationDate == nil,
               transaction.expirationDate == nil {
                ownsLifetimePro = true
            }
        }

        isPro = ownsLifetimePro
    }

    private func listenForTransactions() async {
        for await result in Transaction.updates {
            do {
                let transaction = try verified(result)
                await refreshEntitlement()
                await transaction.finish()
            } catch {
                lastError = L.localized("pro.transaction_unverified")
            }
        }
    }

    private func verified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified:
            throw StoreKitVerificationError.failed
        }
    }
}

private enum StoreKitVerificationError: Error {
    case failed
}
