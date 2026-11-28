package com.shopbooking.support;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

/**
 * 테스트용 시계. 현재 시각을 고정하거나 앞으로 돌릴 수 있다 (PLAN P7).
 * 마감 시각 판정, 기한 만료 스케줄러 등 시간에 따라 달라지는 로직을 테스트할 때 쓴다.
 */
public class MutableClock extends Clock {

    /** 테스트 기본 시각: 2026-12-01 09:00 (Asia/Seoul) */
    public static final Instant DEFAULT_INSTANT = Instant.parse("2026-12-01T00:00:00Z");

    private volatile Instant instant;
    private final ZoneId zone;

    public MutableClock() {
        this(DEFAULT_INSTANT, ZoneOffset.UTC);
    }

    public MutableClock(Instant instant, ZoneId zone) {
        this.instant = instant;
        this.zone = zone;
    }

    public void setInstant(Instant instant) {
        this.instant = instant;
    }

    public void advance(Duration duration) {
        this.instant = this.instant.plus(duration);
    }

    public void reset() {
        this.instant = DEFAULT_INSTANT;
    }

    @Override
    public ZoneId getZone() {
        return zone;
    }

    @Override
    public Clock withZone(ZoneId zone) {
        return new MutableClock(instant, zone);
    }

    @Override
    public Instant instant() {
        return instant;
    }
}
