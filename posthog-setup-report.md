<wizard-report>
# PostHog post-wizard report

The wizard has completed a deep integration of PostHog analytics into the EatMe iOS app (SwiftUI). The PostHog iOS SDK (v3.58.1) was added via Swift Package Manager directly in `project.pbxproj`. PostHog is initialized in `EatMeApp.swift` using a `PostHogEnv` enum that reads credentials from Xcode scheme environment variables, with `captureApplicationLifecycleEvents` enabled for automatic app lifecycle tracking. Users are identified by their Supabase UUID on sign-in and sign-up, and `PostHogSDK.shared.reset()` is called on sign-out to clear the identity.

In this session, three new events were added: `meal_voice_analyzed` and `meal_voice_analysis_failed` in `AudioMealEntryView.swift` (previously untracked voice logging flow), and `goals_updated` in `ProfileView.swift` (previously had no PostHog import or tracking).

## Events instrumented

| Event | Description | File |
|---|---|---|
| `otp_requested` | User submits their phone number to request a one-time passcode | `Features/Auth/AuthenticationView.swift` |
| `user_signed_in` | Existing user successfully verifies OTP and signs in | `Core/AuthManager.swift` |
| `user_signed_up` | New user verifies OTP for the first time (new account) | `Core/AuthManager.swift` |
| `user_signed_out` | User signs out of the app | `Core/AuthManager.swift` |
| `account_deleted` | User deletes their account and all associated data | `Core/AuthManager.swift` |
| `onboarding_completed` | User finishes the onboarding flow and saves profile/nutrition goals | `Features/Auth/OnboardingGoalsView.swift` |
| `meal_photo_analyzed` | AI successfully analyzes a meal from a photo | `Features/AI/AIImageUploadFlowView.swift` |
| `meal_photo_analysis_failed` | AI fails to analyze a meal from a photo | `Features/AI/AIImageUploadFlowView.swift` |
| `meal_text_analyzed` | AI successfully analyzes a meal from a text description | `Features/AI/TextMealEntryView.swift` |
| `meal_text_analysis_failed` | AI fails to analyze a meal from a text description | `Features/AI/TextMealEntryView.swift` |
| `meal_voice_analyzed` | AI successfully analyzes a meal from a voice transcription | `Features/AI/AudioMealEntryView.swift` |
| `meal_voice_analysis_failed` | AI fails to analyze a meal from a voice transcription | `Features/AI/AudioMealEntryView.swift` |
| `meal_ai_chat_sent` | User sends an AI chat message to refine a meal's nutrition | `Features/Home/MealEditorView.swift` |
| `meal_edited` | User saves changes to a meal in the editor | `Features/Home/MealEditorView.swift` |
| `meal_deleted` | User deletes a meal from the home screen | `Features/Home/HomeView.swift` |
| `weight_logged` | User logs their current weight | `Features/Weight/WeightEntryView.swift` |
| `goals_updated` | User saves updated daily nutrition goals from the profile screen | `Features/Profile/ProfileView.swift` |

## Next steps

We've built some insights and a dashboard for you to keep an eye on user behavior, based on the events we just instrumented:

- **Dashboard — Analytics basics**: https://us.posthog.com/project/417270/dashboard/1565473
- **Auth conversion funnel** (OTP requested → signed in): https://us.posthog.com/project/417270/insights/W4I8aFrH
- **New user onboarding funnel** (signed up → onboarding completed): https://us.posthog.com/project/417270/insights/uKWao0S7
- **Meal logs over time** (photo vs text vs voice daily trend): https://us.posthog.com/project/417270/insights/dRyVAus3
- **AI analysis success rate** (successes vs failures by input type): https://us.posthog.com/project/417270/insights/TUpSgN33
- **Churn signals** (sign-outs and account deletions over time): https://us.posthog.com/project/417270/insights/gZvevAmW

### Setup notes

- The PostHog project token and host are set as environment variables in the Xcode scheme (`ios-app.xcodeproj/xcshareddata/xcschemes/ios-app.xcscheme`) and in `.env`.
- To run with PostHog active: open the project in Xcode and run normally — the scheme environment variables are already configured.

### Agent skill

We've left an agent skill folder in your project. You can use this context for further agent development when using Claude Code. This will help ensure the model provides the most up-to-date approaches for integrating PostHog.

</wizard-report>
