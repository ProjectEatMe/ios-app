import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var nutritionStore: NutritionStore
    @State private var notificationsEnabled = true

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                profileHeader
                goalsCard
                settingsCard
                accountSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Profile Header

    private var profileHeader: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.35, green: 0.78, blue: 0.48), Color(red: 0.28, green: 0.65, blue: 0.40)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 88, height: 88)

                Text("A")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 4) {
                Text("Alex")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text("Member since 2024")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 24) {
                statItem(value: "28", label: "Age")
                statDivider
                statItem(value: "72", label: "kg")
                statDivider
                statItem(value: "175", label: "cm")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemGroupedBackground))
            )
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(cardBackground)
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Text(label)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color(uiColor: .separator))
            .frame(width: 1, height: 32)
    }

    // MARK: - Goals Card

    private var goalsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Daily Goals")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                } label: {
                    Text("Edit")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(accentColor)
                }
            }

            VStack(spacing: 12) {
                goalRow(
                    icon: "flame.fill",
                    iconColor: Color(red: 0.95, green: 0.45, blue: 0.35),
                    title: "Calories",
                    value: "\(nutritionStore.goals.calories) kcal"
                )

                goalRow(
                    icon: "bolt.fill",
                    iconColor: Color(red: 0.95, green: 0.62, blue: 0.22),
                    title: "Protein",
                    value: "\(Int(nutritionStore.goals.proteinGrams))g"
                )

                goalRow(
                    icon: "leaf.fill",
                    iconColor: Color(red: 0.35, green: 0.55, blue: 0.95),
                    title: "Carbs",
                    value: "\(Int(nutritionStore.goals.carbGrams))g"
                )

                goalRow(
                    icon: "drop.fill",
                    iconColor: Color(red: 0.85, green: 0.35, blue: 0.45),
                    title: "Fat",
                    value: "\(Int(nutritionStore.goals.fatGrams))g"
                )
            }
        }
        .padding(20)
        .background(cardBackground)
    }

    private func goalRow(icon: String, iconColor: Color, title: String, value: String) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(iconColor.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconColor)
                )

            Text(title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Settings Card

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            VStack(spacing: 4) {
                settingsToggleRow(
                    icon: "bell.fill",
                    iconColor: Color(red: 0.95, green: 0.35, blue: 0.45),
                    title: "Notifications",
                    isOn: $notificationsEnabled
                )

                settingsNavigationRow(
                    icon: "paintpalette.fill",
                    iconColor: Color(red: 0.55, green: 0.45, blue: 0.85),
                    title: "Appearance",
                    value: "System"
                )

                settingsNavigationRow(
                    icon: "person.fill",
                    iconColor: Color(red: 0.35, green: 0.55, blue: 0.95),
                    title: "Activity Level",
                    value: "Moderate"
                )

                settingsNavigationRow(
                    icon: "lock.fill",
                    iconColor: Color(red: 0.45, green: 0.55, blue: 0.60),
                    title: "Privacy",
                    value: nil
                )
            }
        }
        .padding(20)
        .background(cardBackground)
    }

    private func settingsToggleRow(icon: String, iconColor: Color, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(iconColor.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconColor)
                )

            Text(title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(accentColor)
        }
        .padding(.vertical, 8)
    }

    private func settingsNavigationRow(icon: String, iconColor: Color, title: String, value: String?) -> some View {
        Button {
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(iconColor)
                    )

                Text(title)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                if let value = value {
                    Text(value)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.quaternary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Account Section

    private var accountSection: some View {
        VStack(spacing: 12) {
            Button {
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "questionmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Text("Help & Support")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.quaternary)
                }
                .padding(18)
                .background(cardBackground)
            }
            .buttonStyle(.plain)

            Button {
            } label: {
                HStack {
                    Spacer()

                    Text("Log Out")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.35))

                    Spacer()
                }
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(red: 0.95, green: 0.35, blue: 0.35).opacity(0.1))
                )
            }
            .buttonStyle(.plain)

            Text("Version 1.0.0")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.quaternary)
                .padding(.top, 8)
        }
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private var accentColor: Color {
        Color(red: 0.35, green: 0.78, blue: 0.48)
    }
}

// MARK: - Preview

struct ProfileView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ProfileView()
        }
        .environmentObject(NutritionStore.preview)
    }
}
