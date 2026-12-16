"""Unit tests: no database, network, credentials or private files."""
import unittest
from datetime import datetime, timedelta, timezone

from pydantic import ValidationError

from canopy.domain import Reading, advance, status


class ReadingTests(unittest.TestCase):
    def reading(self, **changes):
        values = dict(event_id="sample-1", station_id="north-ridge",
                      observed_at=datetime(2020, 1, 1, tzinfo=timezone.utc),
                      temperature=20, humidity=60, soil_moisture=40)
        return Reading(**(values | changes))

    def test_rejects_invalid_measurements(self):
        for field, value in [("temperature", -51), ("temperature", 71),
                             ("humidity", -1), ("humidity", 101),
                             ("soil_moisture", -1), ("soil_moisture", 101),
                             ("temperature", float("nan")),
                             ("soil_moisture", float("inf"))]:
            with self.subTest(field=field, value=value):
                with self.assertRaises(ValidationError):
                    self.reading(**{field: value})

    def test_rejects_unknown_station_and_invalid_event_id(self):
        for changes in [{"station_id": "unknown"}, {"event_id": "bad/id"}]:
            with self.subTest(changes=changes), self.assertRaises(ValidationError):
                self.reading(**changes)

    def test_rejects_naive_and_future_timestamps(self):
        for observed_at in [datetime(2020, 1, 1),
                            datetime.now(timezone.utc) + timedelta(days=1)]:
            with self.subTest(observed_at=observed_at):
                with self.assertRaises(ValidationError):
                    self.reading(observed_at=observed_at)

    def test_normalizes_timestamp_to_utc(self):
        value = self.reading(observed_at=datetime(
            2020, 1, 1, 2, tzinfo=timezone(timedelta(hours=2))))
        self.assertEqual(value.observed_at, datetime(2020, 1, 1, tzinfo=timezone.utc))

    def test_threshold_boundaries(self):
        self.assertEqual(status({"temperature": 34.9, "soil_moisture": 25}), [])
        self.assertEqual(status({"temperature": 35, "soil_moisture": 25}),
                         ["High temperature"])
        self.assertEqual(status({"temperature": 20, "soil_moisture": 24.9}),
                         ["Low soil moisture"])

    def test_incident_opens_updates_and_recovers(self):
        start = self.reading(temperature=36)
        opened = advance(None, start)
        self.assertEqual(len(opened["incidents"]), 1)
        self.assertIsNone(opened["incidents"][0]["resolved_at"])
        warning = self.reading(event_id="sample-2", temperature=36, soil_moisture=20,
                               observed_at=start.observed_at + timedelta(seconds=1))
        updated = advance(opened, warning)
        self.assertEqual(len(updated["incidents"]), 1)
        self.assertEqual(updated["incidents"][0]["reasons"],
                         ["High temperature", "Low soil moisture"])
        healthy = self.reading(event_id="sample-3",
                               observed_at=start.observed_at + timedelta(seconds=2))
        recovered = advance(updated, healthy)
        self.assertEqual(recovered["reasons"], [])
        self.assertEqual(recovered["incidents"][0]["resolved_at"],
                         healthy.model_dump(mode="json")["observed_at"])

    def test_stale_and_equal_readings_do_not_replace_latest(self):
        latest = self.reading()
        previous = advance(None, latest)
        for age in [0, -1]:
            reading = self.reading(observed_at=latest.observed_at + timedelta(seconds=age))
            with self.subTest(age=age):
                self.assertEqual(advance(previous, reading), previous)

    def test_recovery_followed_by_new_incident(self):
        start = self.reading(temperature=36)
        state = advance(None, start)
        state = advance(state, self.reading(observed_at=start.observed_at + timedelta(seconds=1)))
        state = advance(state, self.reading(event_id="new-incident", temperature=36,
                        observed_at=start.observed_at + timedelta(seconds=2)))
        self.assertEqual(len(state["incidents"]), 2)
        self.assertEqual(state["incidents"][0]["id"], "new-incident")
        self.assertIsNone(state["incidents"][0]["resolved_at"])
        self.assertIsNotNone(state["incidents"][1]["resolved_at"])