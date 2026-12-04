# Contour
Routine, calories, water and inch-loss tracker with cloud sync and a built-in AI dietician (Flutter + Firebase).

- Full beginner setup (Firebase, Google Sheet, APK, updates): **[SETUP_GUIDE.md](SETUP_GUIDE.md)**
- GitHub Actions builds the APK on every push: **Actions → Build APK → Artifacts**.
- AI sits behind `AiNutritionService` (`lib/services/ai_service.dart`). To change provider, add an implementation and return it from `Ai.service()`.
- Backend files: `firestore.rules`, `backend/GoogleSheet_AppsScript.gs`.
