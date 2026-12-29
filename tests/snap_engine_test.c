//
//  snap_engine_test.c — LiveContainer Plus
//  cc -std=c11 -Wall -o /tmp/snap_test tests/snap_engine_test.c payload/window/LCPlusSnapEngine.c -lm && /tmp/snap_test
//
#include "../payload/window/LCPlusSnapEngine.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static int passed, failed;
#define CHECK(cond, ...) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d  ", __func__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static const LCPRect kPhone = { 0, 0, 430, 932 };      // iPhone 16 Plus, dock collapsed
static const LCPRect kPhoneSafe = { 0, 59, 430, 839 }; // dock expanded
static const LCPRect kLandscape = { 0, 0, 932, 430 };
static LCPSnapConfig cfg(double gap) {
    LCPSnapConfig c = { gap, 12, true, true, true, true, 0, 0 };
    return c;
}

static void testNormalize(void) {
    const LCPRect areas[] = { kPhone, kPhoneSafe, kLandscape };
    for (int a = 0; a < 3; a++) {
        for (double gap = 0; gap <= 24; gap += 6) {
            LCPRect f = { 31, 120, 200, 333 };
            LCPRect back = LCPDenormalize(areas[a], LCPNormalize(areas[a], f, gap), gap);
            CHECK(LCPRectNear(f, back, 1e-6), "round trip gap %.0f", gap);
            LCPRect l = LCPDenormalize(areas[a], LCPZoneNorm(LCPZoneLeft), gap), r = LCPDenormalize(areas[a], LCPZoneNorm(LCPZoneRight), gap);
            CHECK(fabs(l.w - r.w) < 1e-9, "halves differ");
            CHECK(fabs(l.x - areas[a].x - gap) < 1e-9, "outer gap left");
            CHECK(fabs(r.x - (l.x + l.w) - gap) < 1e-9, "inner gap");
            CHECK(fabs(areas[a].x + areas[a].w - (r.x + r.w) - gap) < 1e-9, "outer gap right");
        }
    }
}

static void testLayouts(void) {
    LCPRect cells[LCP_MAX_CELLS];
    for (int l = 0; l < LCPLayoutCount; l++) {
        for (int o = 0; o < 2; o++) {
            int n = LCPLayoutCells((LCPLayout)l, o ? kLandscape : kPhone, 3, 2, cells);
            double sum = 0;
            for (int i = 0; i < n; i++) {
                sum += cells[i].w * cells[i].h;
                for (int j = i + 1; j < n; j++) {
                    double ox = fmin(cells[i].x + cells[i].w, cells[j].x + cells[j].w) - fmax(cells[i].x, cells[j].x);
                    double oy = fmin(cells[i].y + cells[i].h, cells[j].y + cells[j].h) - fmax(cells[i].y, cells[j].y);
                    CHECK(!(ox > 1e-9 && oy > 1e-9), "%s cells %d/%d overlap", LCPLayoutName(l), i, j);
                }
            }
            CHECK(fabs(sum - 1) < 1e-9, "%s covers %.3f of the screen", LCPLayoutName(l), sum);
        }
    }
}

static void testTiles(void) {
    LCPRect out[16];
    for (int o = 0; o < 2; o++) {
        for (int style = LCPTileAuto; style <= LCPTileMain; style++) {
            for (int n = 1; n <= 16; n++) {
                LCPTile(o ? kLandscape : kPhone, n, (LCPTileStyle)style, 0.6, out);
                double sum = 0;
                for (int i = 0; i < n; i++) {
                    sum += out[i].w * out[i].h;
                    CHECK(out[i].x > -1e-9 && out[i].y > -1e-9 && out[i].x + out[i].w < 1 + 1e-9 && out[i].y + out[i].h < 1 + 1e-9, "off screen");
                }
                CHECK(fabs(sum - 1) < 1e-9, "style %d n %d covers %.3f", style, n, sum);
            }
        }
        for (int n = 1; n <= 16; n++) {
            LCPTile(o ? kLandscape : kPhone, n, LCPTileCascade, 0.6, out);
            for (int i = 0; i < n; i++) CHECK(out[i].x + out[i].w <= 1 + 1e-9 && out[i].y + out[i].h <= 1 + 1e-9, "cascade %d/%d leaves the screen", i, n);
        }
    }
    LCPTile(kPhone, 2, LCPTileAuto, 0.6, out);
    CHECK(out[0].w == 1 && out[0].h == 0.5, "two windows on a portrait phone should stack");
    LCPTile(kLandscape, 2, LCPTileAuto, 0.6, out);
    CHECK(out[0].w == 0.5 && out[0].h == 1, "two windows in landscape should sit side by side");
    LCPTile(kPhone, 4, LCPTileAuto, 0.6, out);
    CHECK(out[0].w == 0.5 && out[0].h == 0.5, "four windows should be quarters");
}

static void testZones(void) {
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 5, 450, true, LCPTopAuto) == LCPZoneLeft, "left");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 425, 450, true, LCPTopAuto) == LCPZoneRight, "right");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 5, 100, true, LCPTopAuto) == LCPZoneTopLeft, "top left");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 5, 100, false, LCPTopAuto) == LCPZoneLeft, "corners off");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 425, 880, true, LCPTopAuto) == LCPZoneBottomRight, "bottom right");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 215, 60, true, LCPTopAuto) == LCPZoneTop, "portrait top is a half");
    CHECK(LCPZoneAt(kLandscape, kLandscape, 400, 4, true, LCPTopAuto) == LCPZoneFull, "landscape top is full screen");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 215, 60, true, LCPTopFull) == LCPZoneFull, "forced full screen");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 215, 60, true, LCPTopOff) == LCPZoneNone, "top off");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 215, 59 + 18, true, LCPTopAuto) == LCPZoneNone, "a window resting at the top is not a drop on the top");
    CHECK(LCPZoneAt(kPhone, kPhoneSafe, 215, 450, true, LCPTopAuto) == LCPZoneNone, "middle");
}

static void testFill(void) {
    LCPRect o[3] = { { 1.0 / 3, 0, 2.0 / 3, 1 } };
    LCPRect r = LCPFillFree(LCPZoneLeft, o, 1);
    CHECK(fabs(r.w - 1.0 / 3) < 1e-9, "left should fill the free third, got %.3f", r.w);
    r = LCPFillFree(LCPZoneRight, o, 1);
    CHECK(fabs(r.w - 0.5) < 1e-9, "nothing on the left, so a plain half");
    o[0] = LCPRectMake(0.6, 0, 0.4, 0.5);
    r = LCPFillFree(LCPZoneLeft, o, 1);
    CHECK(fabs(r.w - 0.5) < 1e-9, "a side that is only half covered does not count");
    o[1] = LCPRectMake(0.6, 0.5, 0.4, 0.5);
    r = LCPFillFree(LCPZoneLeft, o, 2);
    CHECK(fabs(r.w - 0.6) < 1e-9, "two stacked windows leave 0.6");
    o[1].x = 0.7; o[1].w = 0.3;
    r = LCPFillFree(LCPZoneLeft, o, 2);
    CHECK(fabs(r.w - 0.5) < 1e-9, "a ragged edge can't be filled");
}

static void testMagnet(void) {
    LCPLine line = { 100, LCPProbeMin, 1 };
    LCPMagnet m = { 0 };
    CHECK(LCPMagnetUpdate(&m, 113, 213, &line, 1, 12, true) == 0, "13 pt away: free");
    CHECK(LCPMagnetUpdate(&m, 111, 211, &line, 1, 12, false) == 0, "fast finger: no grab");
    CHECK(LCPMagnetUpdate(&m, 111, 211, &line, 1, 12, true) == -11, "grab");
    CHECK(LCPMagnetUpdate(&m, 117, 217, &line, 1, 12, false) == -17, "held past the grab distance");
    CHECK(LCPMagnetUpdate(&m, 119, 219, &line, 1, 12, true) == 0 && !m.locked, "released at 1.5x");
    // jitter right at the grab distance must not flicker
    int flips = 0;
    bool last = false;
    m.locked = false;
    for (int i = 0; i < 100; i++) {
        double p = 112 + ((i % 2) ? 1.5 : -1.5);
        LCPMagnetUpdate(&m, p, p + 100, &line, 1, 12, true);
        if (m.locked != last) flips++;
        last = m.locked;
    }
    CHECK(flips == 1, "%d flips while hovering at the threshold", flips);
}

static void testMoveSimulation(void) {
    // Drag a 260 pt window slowly across an empty phone screen and measure how much of the way it is stuck
    LCPSnapConfig c = cfg(0);
    LCPLine lines[LCP_MAX_LINES];
    LCPMagnet m = { 0 };
    int stuck = 0, total = 0;
    for (double x = -30; x <= 200; x += 1) {
        LCPRect w = { x, 300, 260, 300 };
        int n = LCPMoveLines(kPhone, w, NULL, 0, &c, 0, lines);
        LCPMagnetUpdate(&m, x, x + 260, lines, n, c.strength, true);
        stuck += m.locked;
        total++;
    }
    double share = 100.0 * stuck / total;
    // the previous rule set: every edge and the center against 0, 1/4, 1/3, 1/2, 2/3, 3/4, 1 with a 20 pt pull
    const double f[7] = { 0, .25, 1.0 / 3, .5, 2.0 / 3, .75, 1 };
    int old = 0;
    for (double x = -30; x <= 200; x += 1) {
        bool hit = false;
        for (int i = 0; i < 7; i++) for (int p = 0; p < 3; p++) if (fabs(430 * f[i] - (x + 130 * p)) <= 20) hit = true;
        old += hit;
    }
    printf("     free window across a 430 pt screen: stuck %.0f%% of the way (previous rules: %.0f%%)\n", share, 100.0 * old / total);
    CHECK(share < 40, "still too sticky: %.0f%%", share);

    // A window that is a third wide finds all three thirds exactly
    LCPRect third = LCPDenormalize(kPhone, LCPRectMake(0, 0, 1.0 / 3, 1), 8);
    LCPSnapConfig g = cfg(8);
    for (int i = 0; i < 3; i++) {
        LCPRect want = LCPDenormalize(kPhone, LCPRectMake(i / 3.0, 0, 1.0 / 3, 1), 8);
        LCPRect w = third;
        w.x = want.x + 7;
        LCPMagnet t = { 0 };
        int n = LCPMoveLines(kPhone, w, NULL, 0, &g, 0, lines);
        double d = LCPMagnetUpdate(&t, w.x, w.x + w.w, lines, n, 12, true);
        CHECK(fabs(w.x + d - want.x) < 0.01, "third %d lands at %.2f instead of %.2f", i, w.x + d, want.x);
    }
}

static void testNeighbours(void) {
    LCPSnapConfig c = cfg(10);
    LCPLine lines[LCP_MAX_LINES];
    LCPRect other = { 40, 200, 150, 300 };
    LCPRect w = { 195, 250, 180, 200 };
    LCPMagnet m = { 0 };
    int n = LCPMoveLines(kPhone, w, &other, 1, &c, 0, lines);
    double d = LCPMagnetUpdate(&m, w.x, w.x + w.w, lines, n, 12, true);
    CHECK(fabs(w.x + d - 200) < 1e-9, "docks beside the other window with the gap, got %.1f", w.x + d);
    LCPRect far = { 40, 700, 150, 200 };
    LCPRect high = { 195, 100, 180, 200 };
    LCPSnapConfig only = { 10, 12, false, false, true, false, 0, 0 };
    CHECK(LCPMoveLines(kPhone, high, &far, 1, &only, 0, lines) == 0, "a window far below must not attract");
}

static void testSettle(void) {
    LCPSnapConfig c = cfg(0);
    bool placed = false;
    LCPRect w = { 0, 0, 430, 480 }; // top window, bottom edge released near the middle
    LCPRect n = LCPSettle(kPhone, w, &c, LCPEdgeBottom, 20, &placed);
    CHECK(placed && fabs(n.h - 0.5) < 1e-9, "looks like a half, becomes a half (%.3f)", n.h);
    w = LCPRectMake(0, 0, 430, 250);
    n = LCPSettle(kPhone, w, &c, LCPEdgeBottom, 20, &placed);
    CHECK(placed && fabs(n.h - 0.25) < 1e-9, "looks like a quarter, becomes a quarter (%.3f)", n.h);
    w = LCPRectMake(0, 0, 430, 390);
    n = LCPSettle(kPhone, w, &c, LCPEdgeBottom, 20, &placed);
    CHECK(!placed && fabs(n.h * 932 - 390) < 1e-6, "in between: size is left alone");
    w = LCPRectMake(37, 100, 220, 300);
    n = LCPSettle(kPhone, w, &c, LCPEdgeRight, 20, &placed);
    CHECK(!placed && LCPRectNear(LCPDenormalize(kPhone, n, 0), w, 1e-6), "floating window is left alone");
    c.cols = 3; c.rows = 3;
    n = LCPSettle(kPhone, LCPRectMake(130, 300, 160, 330), &c, 15, 20, &placed);
    CHECK(placed && LCPRectNear(n, LCPRectMake(1.0 / 3, 1.0 / 3, 1.0 / 3, 1.0 / 3), 1e-9), "grid cell");
}

static void testLinked(void) {
    // Quarters: dragging the divider of the upper pair must not touch the lower pair
    for (double gap = 0; gap <= 12; gap += 12) {
        LCPRect q[4];
        LCPLinkRole roles[4];
        for (int i = 0; i < 4; i++) q[i] = LCPDenormalize(kPhone, LCPRectMake(0.5 * (i % 2), 0.5 * (i / 2), 0.5, 0.5), gap);
        LCPRect low = q[2];
        CHECK(LCPFindLinks(q, 4, 0, LCPEdgeRight, gap, roles) == 1 && roles[1] == LCPLinkOpposite, "only the direct neighbour");
        LCPApplyLinked(q, 4, 0, LCPEdgeRight, 260, gap, roles, 80);
        CHECK(fabs(q[0].x + q[0].w - 260) < 1e-9 && fabs(q[1].x - 260 - gap) < 1e-9, "divider moved both");
        CHECK(fabs(q[1].x + q[1].w - (430 - gap)) < 1e-9, "far edge stays");
        CHECK(LCPRectNear(q[2], low, 0), "lower pair untouched");
    }
    // One tall window beside two stacked ones: all three share the divider, whichever is grabbed
    LCPRect s[3] = { { 0, 0, 200, 932 }, { 200, 0, 230, 466 }, { 200, 466, 230, 466 } };
    LCPLinkRole roles[3];
    CHECK(LCPFindLinks(s, 3, 1, LCPEdgeLeft, 0, roles) == 2, "tall window and the other stacked one join");
    CHECK(roles[0] == LCPLinkOpposite && roles[2] == LCPLinkSame, "roles");
    LCPApplyLinked(s, 3, 1, LCPEdgeLeft, 400, 0, roles, 80);
    CHECK(fabs(s[1].w - 80) < 1e-9 && fabs(s[2].w - 80) < 1e-9 && fabs(s[0].w - 350) < 1e-9, "stops at the minimum size");
    LCPApplyLinked(s, 3, 1, LCPEdgeLeft, 10, 0, roles, 80);
    CHECK(fabs(s[0].w - 80) < 1e-9 && fabs(s[1].x - 80) < 1e-9, "and at the neighbour's minimum");
}

static void testFuzz(void) {
    srand(7);
    LCPLine lines[LCP_MAX_LINES];
    for (int k = 0; k < 200000; k++) {
        LCPRect o[15];
        int n = rand() % 16;
        for (int i = 0; i < n; i++) o[i] = LCPRectMake(rand() % 500 - 40, rand() % 1000 - 40, 80 + rand() % 400, 80 + rand() % 900);
        LCPSnapConfig c = { rand() % 25, rand() % 41, rand() % 2, rand() % 2, rand() % 2, rand() % 2, rand() % 9, rand() % 9 };
        LCPRect w = { rand() % 500 - 40, rand() % 1000 - 40, 80 + rand() % 400, 80 + rand() % 900 };
        LCPRect area = (k % 3) ? kPhone : kLandscape;
        LCPMagnet m = { 0 };
        int count = LCPMoveLines(area, w, o, n, &c, k & 1, lines);
        double d = LCPMagnetUpdate(&m, w.x, w.x + w.w, lines, count, c.strength, true);
        if (!(count <= LCP_MAX_LINES && fabs(d) <= c.strength + 1e-9)) { CHECK(false, "magnet moved %.2f with strength %.0f", d, c.strength); return; }
        int edge = 1 << (rand() % 4);
        count = LCPResizeLines(area, w, o, n, &c, edge, lines);
        bool placed = false;
        LCPRect s = LCPSettle(area, w, &c, edge, 20, &placed);
        LCPRect f = LCPDenormalize(area, s, c.gap);
        if (!isfinite(f.x + f.y + f.w + f.h) || (placed && (s.w <= 0 || s.h <= 0))) { CHECK(false, "settle broke"); return; }
        if (n > 1) {
            LCPLinkRole roles[15];
            int self = rand() % n;
            LCPFindLinks(o, n, self, edge, c.gap, roles);
            LCPApplyLinked(o, n, self, edge, rand() % 900, c.gap, roles, LCP_MIN_SIDE);
            for (int i = 0; i < n; i++) if (o[i].w < LCP_MIN_SIDE - 1e-6 || o[i].h < LCP_MIN_SIDE - 1e-6) { CHECK(false, "window below minimum"); return; }
        }
    }
    passed++;
}

int main(void) {
    testNormalize(); testLayouts(); testTiles(); testZones(); testFill(); testMagnet();
    testMoveSimulation(); testNeighbours(); testSettle(); testLinked(); testFuzz();
    printf("snap engine: %d checks passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
