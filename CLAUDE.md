# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

This is a SwiftUI iOS app using Xcode. Open `ios-app.xcodeproj` in Xcode.

**Required environment variables** (set in Xcode scheme):
- `POSTHOG_PROJECT_TOKEN` - PostHog analytics token
- `POSTHOG_HOST` - PostHog API host
- `OPENAI_API_KEY` - Set in scheme OR bundle as `RuntimeSecrets.env`

Build: `xcodebuild -scheme ios-app -destination 'platform=iOS Simulator,name=iPhone 16'`

Run tests: `xcodebuild test -scheme ios-app -destination 'platform=iOS Simulator,name=iPhone 16'`

## Architecture

### Directory Structure
- `App/` - App entry point (`EatMeApp.swift`), root navigation, tab views
- `Core/` - Shared infrastructure: auth, database, analytics, nutrition logic
- `Features/` - Feature modules organized by tab: Home, Stats, Profile, AI, Auth, Weight
- `Resources/` - Assets, AI prompt templates (`meal-analysis-prompt.txt`, `coach-system-prompt.txt`)

### Key Patterns

**State Management**: `@MainActor` ObservableObjects with `@Published` properties
- `AuthManager.shared` - Singleton managing auth state, onboarding flow
- `NutritionStore` - Central state for meals, nutrition goals, weight entries, profile data

**Backend**: Supabase (auth + database + storage)
- `SupabaseClient.swift` - Global `supabase` client instance
- `DatabaseService` - Actor-based service for all DB operations (profiles, meals, goals, weight_entries)
- `SupabaseModels.swift` - DB models with `DB` prefix (e.g., `DBMeal`, `DBProfile`)

**AI Integration**: OpenAI API via `OpenAIImageUploader`
- Implements `AIImageUploading`, `AITextAnalyzing`, `AIMealEditing` protocols
- Uses GPT-4o for meal photo analysis and text-based meal entry
- Prompts loaded from `Resources/meal-analysis-prompt.txt`

**Analytics**: PostHog SDK (v3.58.1)
- Initialized in `EatMeApp.swift` using `PostHogEnv` enum reading from Xcode scheme env vars
- Session replay enabled with `maskAllTextInputs = true` for privacy
- `captureApplicationLifecycleEvents = true` for automatic app lifecycle tracking
- User identified by Supabase UUID on sign-in/sign-up; `reset()` called on sign-out
- `AnalyticsService` for centralized error tracking with categories (network, ai_analysis, database, auth, permission)

### Data Flow

1. User logs meal (photo/text/audio) → `AIImageUploadService` → OpenAI API → `MealAnalysis`
2. `NutritionStore.completePendingMeal()` updates local state immediately
3. `DatabaseService` persists to Supabase asynchronously
4. Thumbnails uploaded to `meal_photos` storage bucket with signed URLs

### Nutrition Calculation

`NutritionCalculator.swift` uses Mifflin-St Jeor equation for BMR/TDEE calculation. Key methods:
- `calculate(for: UserProfile)` - Full calculation with macro breakdown
- `recalculateMacrosForCalories()` - Adjusts macros when calories change
- `redistributeForProteinChange()` - Keeps total calories fixed when protein changes

## Dependencies

Swift Package Manager (defined in Xcode project):
- `posthog-ios` - Analytics and session replay
- `supabase-swift` - Backend services

## PostHog Events

| Event | Description | File |
|---|---|---|
| `otp_requested` | User submits phone number to request OTP | `Features/Auth/AuthenticationView.swift` |
| `user_signed_in` | Existing user verifies OTP and signs in | `Core/AuthManager.swift` |
| `user_signed_up` | New user verifies OTP (new account) | `Core/AuthManager.swift` |
| `user_signed_out` | User signs out | `Core/AuthManager.swift` |
| `account_deleted` | User deletes account and all data | `Core/AuthManager.swift` |
| `onboarding_completed` | User finishes onboarding flow | `Features/Auth/OnboardingGoalsView.swift` |
| `meal_photo_analyzed` | AI analyzes meal from photo | `Features/AI/AIImageUploadFlowView.swift` |
| `meal_photo_analysis_failed` | AI fails to analyze meal photo | `Features/AI/AIImageUploadFlowView.swift` |
| `meal_text_analyzed` | AI analyzes meal from text | `Features/AI/TextMealEntryView.swift` |
| `meal_text_analysis_failed` | AI fails to analyze meal text | `Features/AI/TextMealEntryView.swift` |
| `meal_voice_analyzed` | AI analyzes meal from voice | `Features/AI/AudioMealEntryView.swift` |
| `meal_voice_analysis_failed` | AI fails to analyze meal voice | `Features/AI/AudioMealEntryView.swift` |
| `meal_ai_chat_sent` | User sends AI chat to refine meal | `Features/Home/MealEditorView.swift` |
| `meal_edited` | User saves meal changes | `Features/Home/MealEditorView.swift` |
| `meal_deleted` | User deletes a meal | `Features/Home/HomeView.swift` |
| `weight_logged` | User logs weight | `Features/Weight/WeightEntryView.swift` |
| `goals_updated` | User saves nutrition goals | `Features/Profile/ProfileView.swift` |
| `meal_reminder_time_changed` | User changes meal reminder time (meal, time) | `Features/Profile/ProfileView.swift` |
| `tab_switched` | User switches tabs (with from_tab/to_tab) | `App/MainTabView.swift` |
| `app_error` | Error with category and context | via `AnalyticsService.trackError()` |

## Database Tables

- `profiles` - User profile with nutrition preferences
- `nutrition_goals` - Per-user calorie/macro targets
- `meals` - Logged meals with nutrition data
- `meal_chats` - Chat history for meal editing conversations
- `weight_entries` - Daily weight logs

## PostHog Integration Notes

- Credentials configured in Xcode scheme (`ios-app.xcodeproj/xcshareddata/xcschemes/ios-app.xcscheme`) and `.env`
- Use `/posthog:posthog-instrumentation` skill to add new event tracking
- Dashboard: https://us.posthog.com/project/417270/dashboard/1565473
