import SwiftUI

private struct ProfileDetail: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let systemImage: String
    let showsChevron: Bool
}

private struct PreferenceLink: Identifiable {
    let id = UUID()
    let title: String
    let value: String?
    let systemImage: String
}

struct ProfileView: View {
    @EnvironmentObject private var nutritionStore: NutritionStore
    @State private var notificationsEnabled = true

    private let personalInfo = [
        ProfileDetail(title: "Name", value: "Alex", systemImage: "person", showsChevron: false),
        ProfileDetail(title: "Age", value: "28", systemImage: "calendar", showsChevron: false),
        ProfileDetail(title: "Weight", value: "72 kg", systemImage: "scalemass", showsChevron: false),
        ProfileDetail(title: "Height", value: "175 cm", systemImage: "ruler", showsChevron: false),
        ProfileDetail(title: "Activity Level", value: "Moderate", systemImage: "target", showsChevron: true)
    ]

    private let preferenceLinks = [
        PreferenceLink(title: "Appearance", value: "Light", systemImage: "paintpalette"),
        PreferenceLink(title: "Privacy & Data", value: nil, systemImage: "lock.shield"),
        PreferenceLink(title: "Help & Support", value: nil, systemImage: "questionmark.circle")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                header

                section(title: "Personal Info") {
                    outlinedCard {
                        detailRows(personalInfo)
                    }
                }

                section(title: "My Goals") {
                    outlinedCard {
                        detailRows(goalDetails)
                    }
                }

                section(title: "Preferences") {
                    outlinedCard {
                        VStack(spacing: 0) {
                            notificationRow

                            ForEach(preferenceLinks.indices, id: \.self) { index in
                                if index > 0 {
                                    Divider()
                                        .overlay(Color.black.opacity(0.55))
                                }

                                preferenceRow(preferenceLinks[index])
                            }
                        }
                    }
                }

                logoutButton
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 130)
        }
        .background(screenBackground)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 18) {
            Text("My Profile")
                .font(.system(size: 40, weight: .medium, design: .rounded))
                .foregroundStyle(primaryTextColor)
                .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                Circle()
                    .fill(cardBackgroundColor)
                    .overlay(
                        Circle()
                            .stroke(borderColor, lineWidth: 2.5)
                    )

                Image(systemName: "person.crop.circle")
                    .font(.system(size: 68, weight: .ultraLight))
                    .foregroundStyle(primaryTextColor.opacity(0.9))
            }
            .frame(width: 108, height: 108)
        }
    }

    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryTextColor)

            content()
        }
    }

    private func outlinedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(cardBackgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(borderColor, lineWidth: 2)
        )
    }

    private func detailRows(_ items: [ProfileDetail]) -> some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                if index > 0 {
                    Divider()
                        .overlay(dividerColor)
                }

                detailRow(items[index])
            }
        }
    }

    private func detailRow(_ item: ProfileDetail) -> some View {
        HStack(spacing: 14) {
            rowIcon(item.systemImage)

            Text(item.title)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryTextColor)

            Spacer(minLength: 12)

            Text(item.value)
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .foregroundStyle(secondaryTextColor)

            if item.showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tertiaryTextColor)
            }
        }
        .padding(.vertical, 18)
    }

    private var notificationRow: some View {
        HStack(spacing: 14) {
            rowIcon("bell")

            Text("Notifications")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryTextColor)

            Spacer(minLength: 12)

            Toggle("", isOn: $notificationsEnabled)
                .labelsHidden()
                .tint(Color(red: 0.48, green: 0.75, blue: 0.34))
        }
        .padding(.vertical, 18)
    }

    private func preferenceRow(_ item: PreferenceLink) -> some View {
        HStack(spacing: 14) {
            rowIcon(item.systemImage)

            Text(item.title)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryTextColor)

            Spacer(minLength: 12)

            if let value = item.value {
                Text(value)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(secondaryTextColor)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tertiaryTextColor)
        }
        .padding(.vertical, 18)
    }

    private var logoutButton: some View {
        Button {
        } label: {
            Text("Log Out")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryTextColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(cardBackgroundColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(borderColor, lineWidth: 2)
                )
        }
        .buttonStyle(.plain)
    }

    private func rowIcon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(primaryTextColor.opacity(0.9))
            .frame(width: 30)
    }

    private var screenBackground: some View {
        Color(uiColor: .systemGroupedBackground)
            .ignoresSafeArea()
    }

    private var cardBackgroundColor: Color {
        Color(uiColor: .secondarySystemGroupedBackground)
    }

    private var primaryTextColor: Color {
        Color(uiColor: .label)
    }

    private var secondaryTextColor: Color {
        Color(uiColor: .secondaryLabel)
    }

    private var tertiaryTextColor: Color {
        Color(uiColor: .tertiaryLabel)
    }

    private var borderColor: Color {
        Color(uiColor: .separator)
    }

    private var dividerColor: Color {
        Color(uiColor: .separator)
    }

    private var goalDetails: [ProfileDetail] {
        [
            ProfileDetail(
                title: "Protein Goal",
                value: "\(Int(nutritionStore.goals.proteinGrams.rounded())) g/day",
                systemImage: "target",
                showsChevron: true
            ),
            ProfileDetail(
                title: "Calorie Goal",
                value: "\(nutritionStore.goals.calories) kcal/day",
                systemImage: "flame",
                showsChevron: true
            ),
            ProfileDetail(title: "Weight Goal", value: "68 kg", systemImage: "scalemass", showsChevron: true)
        ]
    }
}

struct ProfileView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ProfileView()
        }
        .environmentObject(NutritionStore.preview)
    }
}
