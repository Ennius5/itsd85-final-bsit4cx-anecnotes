<?php

return [
    // How long the adviser may correct a roll call after first saving it (US-08), by the phone's clock.
    'edit_window_minutes' => (int) env('ATTENDANCE_EDIT_WINDOW_MINUTES', 15),

    // A save whose phone clock differs from the server clock by more than this is flagged clock_skew.
    'clock_skew_minutes' => (int) env('ATTENDANCE_CLOCK_SKEW_MINUTES', 10),

    // A student absent on this many school days in a row raises a behavior flag for guidance.
    'absence_streak_days' => max(2, (int) env('ABSENCE_STREAK_DAYS', 3)),
];
