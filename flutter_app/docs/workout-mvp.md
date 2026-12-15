# Workout and strength tracking

The canonical Flutter app opens **Workouts** from Home. The module works without an account and stores its records on this device. It has no Proto backend sync yet.

## What is included

- A searchable built-in exercise library covering chest, back, shoulders, arms, legs, glutes, core, cardio and full body, with bodyweight, dumbbell, barbell, machine, band and cable options. Built-in instructions are text only. Users can create, edit and delete their own exercises.
- Built-in Push/Pull/Legs, Upper/Lower, Full Body and Beginner Full Body templates. These are examples; copying one creates an editable user plan. User plans support weekdays, exercise order, targets, suggested weights and rest periods.
- Live workouts from a plan or an empty session, with exercise and set editing, notes, timed exercises, pause/resume, and a rest timer with presets or a custom duration. Completing a set can start its configured rest timer. Finishing requires confirmation.
- Workout history with completed and incomplete sets, session notes and confirmed deletion. Plans and sessions hold exercise snapshots, so edits or deletions in the library do not rewrite past results.
- Weekly count, duration, volume and consistency; exercise-specific progress, best weight, best reps and estimated one-repetition maximum. These are derived from saved, finished workouts. Volume is completed, unskipped sets × weight × reps. The one-repetition maximum uses the Epley estimate only for completed sets of 1–10 reps and is labelled as an estimate.
- A read-only overview alongside Activity steps and GPS time and Nutrition intake. Gym duration is kept separate from GPS duration, and workout estimates do not change food goals or records.

## Storage and recovery

The workout feature uses its own Sembast database (`proto_workouts_v1`) with separate collections for custom exercises, plans and sessions. It uses the existing platform database approach: local file on supported native platforms and browser storage on web. Writes are serialized; a recording session is checkpointed every five seconds. On restart, a recording session reopens **paused**, using only the last saved elapsed time. A failed checkpoint pauses recording in memory so the user can retry while the app remains open. Other failed writes leave the prior saved state intact.

The models have stable UUIDs and JSON serialization. The storage interface keeps a future backend repository possible without coupling to the existing commerce or activity storage.

## Limits and next work

Built-in exercise guidance is concise text; no licensed images or video are bundled. Workout summaries are local to this app installation and do not sync between devices. A force close can lose up to the last five seconds of elapsed time, and edits still being typed at the instant of termination may not be saved. Device-specific workout ergonomics and persistence should be checked on a physical phone before release. A future milestone can add an opt-in Proto sync protocol, conflict handling, export and backup.
