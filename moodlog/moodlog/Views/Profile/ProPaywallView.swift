//
//  ProPaywallView.swift
//  moodlog
//
//  One-time MoodLog Pro purchase screen.
//

import SwiftUI

struct ProPaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: ProEntitlementStore

    @MainActor
    init(store: ProEntitlementStore? = nil) {
        self.store = store ?? .shared
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    hero
                    benefits
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundColor(Color("AccentColor"))
                        Text(L.localized("pro.future_features_note"))
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    if store.isPro {
                        ownedSection
                    } else {
                        purchaseSection
                    }
                    legalSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.localized("pro.close")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await store.restorePurchases() }
                    } label: {
                        Text(
                            store.isRestoring
                                ? L.localized("pro.restoring")
                                : L.localized("pro.restore")
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .disabled(store.isPurchasing || store.isRestoring)
                }
            }
            .alert(L.localized("pro.alert_title"), isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { store.lastError = nil } }
            )) {
                Button(L.localized("checkin.alert_ok")) {
                    store.lastError = nil
                }
            } message: {
                Text(store.lastError ?? "")
            }
            .onChange(of: store.isPro) { isPro in
                if isPro {
                    dismiss()
                }
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color("AccentColor").opacity(0.12))
                    .frame(width: 84, height: 84)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(Color("AccentColor"))
            }

            Text(String(format: L.localized("pro.product_name"), L.appDisplayName))
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 12)
    }

    private var benefits: some View {
        VStack(spacing: 0) {
            benefitRow(
                icon: "doc.richtext",
                title: L.localized("pro.benefit_report_title"),
                detail: L.localized("pro.benefit_report_detail")
            )
        }
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(18)
    }

    private func benefitRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color("AccentColor"))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .font(.caption.bold())
                .foregroundColor(Color("SuccessColor"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var purchaseSection: some View {
        VStack(spacing: 12) {
            Button {
                Task { await store.purchase() }
            } label: {
                HStack(spacing: 8) {
                    if store.isPurchasing {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(String(format: L.localized("pro.purchase_button"), store.displayPrice))
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundColor(.white)
                .background(
                    LinearGradient(
                        colors: [Color("AccentColor"), Color("AccentLightColor")],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(16)
            }
            .disabled(store.isPurchasing || store.isRestoring || store.isLoading)

            Text(L.localized("pro.one_time_note"))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var ownedSection: some View {
        VStack(spacing: 10) {
            Label(L.localized("pro.owned_title"), systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundColor(Color("SuccessColor"))
            Text(L.localized("pro.owned_subtitle"))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(Color("SuccessColor").opacity(0.09))
        .cornerRadius(16)
    }

    private var legalSection: some View {
        VStack(spacing: 10) {
            Text(L.localized("pro.privacy_note"))
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 16) {
                if let privacyURL = AppLinks.privacy {
                    Link(L.localized("pro.privacy"), destination: privacyURL)
                }
                if AppLinks.privacy != nil && AppLinks.terms != nil {
                    Text("·")
                        .foregroundColor(.secondary)
                }
                if let termsURL = AppLinks.terms {
                    Link(L.localized("pro.terms"), destination: termsURL)
                }
            }
            .font(.caption)
            .foregroundColor(Color("AccentColor"))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

}

#Preview {
    ProPaywallView()
}
