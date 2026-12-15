# Unified Health dashboard

Open **Health dashboard** from Proto Home or the Health item in the bottom navigation. It summarizes the selected day and links to Activity, Nutrition and Workouts. It works locally without an account.

The dashboard has no database. `HealthDashboardData` reads the existing Activity, Nutrition and Workout controllers and derives daily summaries, goal progress, trends and observations. Controller notifications update the screen after edits or deletions. It never adds GPS steps to device health steps, food intake to activity energy, or unfinished workouts to completed workout totals.

Daily steps retain their Health Connect or HealthKit attribution. A missing step reading is shown as unavailable. Nutrition uses logged meals and the existing nutrient calculations; an unlogged day and unknown nutrient fields remain unknown. GPS distance and duration come from existing activity sessions. Workout count, duration and volume use finished workout sessions; a scheduled workout is marked complete only when a finished session belongs to that plan.

The goal editor saves daily steps through Activity, calorie/protein/water goals through Nutrition, and the new weekly workout target through the existing Workout store. The Activity default step goal is labelled as a default until the user sets one. Workout targets apply to the current week; no historical target is inferred for older weeks. Goal changes do not alter past activity or nutrition records. These are three independent local stores, so a storage failure during a combined edit can leave some goals saved; the user can reopen the editor and retry.

The date selector and 7, 14 and 30 day trends show recorded values only. Missing days are marked with a dash. Insights are simple observations from available records and configured goals; they use no AI or external service. Body weight and measurements are absent because Proto does not yet have a recorded measurement feature.

The screen attempts a nonprompting step refresh when opened. A user may need to grant health access in Activity before readings appear. History remains on this device, and the dashboard has no sync. Physical-device layout and health permissions still need release testing.
