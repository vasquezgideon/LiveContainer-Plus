//
//  LCPlusSnapEngine.c — LiveContainer Plus
//
#include "LCPlusSnapEngine.h"
#include <math.h>
#include <stddef.h>

static double clampd(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }

LCPRect LCPRectMake(double x, double y, double w, double h) {
    LCPRect r = { x, y, w, h };
    return r;
}

bool LCPRectNear(LCPRect a, LCPRect b, double t) {
    return fabs(a.x - b.x) <= t && fabs(a.y - b.y) <= t && fabs(a.x + a.w - b.x - b.w) <= t && fabs(a.y + a.h - b.y - b.h) <= t;
}

// Half a gap is taken off the area and added to the frame, so neighbouring cells touch in normalized space.
LCPRect LCPNormalize(LCPRect a, LCPRect f, double gap) {
    double aw = a.w - gap, ah = a.h - gap;
    if (aw <= 0 || ah <= 0) return LCPRectMake(0, 0, 1, 1);
    return LCPRectMake((f.x - a.x - gap) / aw, (f.y - a.y - gap) / ah, (f.w + gap) / aw, (f.h + gap) / ah);
}

LCPRect LCPDenormalize(LCPRect a, LCPRect n, double gap) {
    double aw = a.w - gap, ah = a.h - gap;
    return LCPRectMake(a.x + gap + n.x * aw, a.y + gap + n.y * ah, n.w * aw - gap, n.h * ah - gap);
}

#pragma mark - Magnet

static void addLine(LCPLine *out, int *n, double at, int probes, double reach) {
    if (*n >= LCP_MAX_LINES) return;
    for (int i = 0; i < *n; i++) {
        if (fabs(out[i].at - at) < 0.5) { // same place: merge instead of competing
            if (out[i].probes == probes || reach >= out[i].reach) {
                out[i].probes |= probes;
                out[i].reach = fmax(out[i].reach, reach);
                return;
            }
        }
    }
    out[*n].at = at;
    out[*n].probes = probes;
    out[*n].reach = reach;
    (*n)++;
}

typedef struct { double lo, hi; } Span;
static Span spanOf(LCPRect r, int axis) {
    Span s = axis == 0 ? (Span){ r.x, r.x + r.w } : (Span){ r.y, r.y + r.h };
    return s;
}

// Windows far away on the other axis are not attractive, otherwise lines appear out of nowhere.
static bool areNeighbours(LCPRect a, LCPRect b, int axis) {
    Span p = spanOf(a, 1 - axis), q = spanOf(b, 1 - axis);
    return p.lo < q.hi + 24 && q.lo < p.hi + 24;
}

static double cellSize(Span area, int n, int k, double gap) {
    return ((area.hi - area.lo) - gap) * k / n - gap;
}

static double cellStart(Span area, int n, int i, double gap) {
    return area.lo + gap + ((area.hi - area.lo) - gap) * i / n;
}

int LCPMoveLines(LCPRect area, LCPRect win, const LCPRect *others, int count, const LCPSnapConfig *cfg, int axis, LCPLine *out) {
    int n = 0;
    Span a = spanOf(area, axis), w = spanOf(win, axis);
    double size = w.hi - w.lo, gap = cfg->gap;
    if (cfg->edges) {
        addLine(out, &n, a.lo + gap, LCPProbeMin, 1.0);
        addLine(out, &n, a.hi - gap, LCPProbeMax, 1.0);
    }
    if (cfg->center) addLine(out, &n, (a.lo + a.hi) / 2, LCPProbeMid, 0.7);
    if (cfg->fractions) {
        // Only positions that make sense for this window's own size: a third snaps to thirds, a quarter to quarters
        for (int d = 2; d <= 4; d++) {
            for (int k = 1; k < d; k++) {
                if (d == 4 && k == 2) continue; // same as a half
                if (fabs(size - cellSize(a, d, k, gap)) > 3) continue;
                for (int i = 0; i + k <= d; i++) addLine(out, &n, cellStart(a, d, i, gap), LCPProbeMin, 0.9);
            }
        }
    }
    int cells = axis == 0 ? cfg->cols : cfg->rows;
    for (int i = 0; i < cells; i++) {
        addLine(out, &n, cellStart(a, cells, i, gap), LCPProbeMin, 1.0);
        addLine(out, &n, cellStart(a, cells, i, gap) + cellSize(a, cells, 1, gap), LCPProbeMax, 1.0);
    }
    if (cfg->windows) {
        for (int i = 0; i < count; i++) {
            if (!areNeighbours(win, others[i], axis)) continue;
            Span o = spanOf(others[i], axis);
            addLine(out, &n, o.hi + gap, LCPProbeMin, 1.0);
            addLine(out, &n, o.lo - gap, LCPProbeMax, 1.0);
            addLine(out, &n, o.lo, LCPProbeMin, 0.7);
            addLine(out, &n, o.hi, LCPProbeMax, 0.7);
        }
    }
    return n;
}

int LCPResizeLines(LCPRect area, LCPRect win, const LCPRect *others, int count, const LCPSnapConfig *cfg, int edge, LCPLine *out) {
    int n = 0;
    int axis = (edge == LCPEdgeLeft || edge == LCPEdgeRight) ? 0 : 1;
    bool maxEdge = edge == LCPEdgeRight || edge == LCPEdgeBottom;
    int probe = maxEdge ? LCPProbeMax : LCPProbeMin;
    Span a = spanOf(area, axis), w = spanOf(win, axis);
    double gap = cfg->gap;
    if (cfg->edges) addLine(out, &n, maxEdge ? a.hi - gap : a.lo + gap, probe, 1.0);
    if (cfg->fractions) {
        for (int d = 2; d <= 4; d++) {
            for (int k = 1; k < d; k++) {
                double s = cellSize(a, d, k, gap);
                double at = maxEdge ? w.lo + s : w.hi - s;
                if (at > a.lo - 1 && at < a.hi + 1) addLine(out, &n, at, probe, 0.75);
            }
        }
    }
    int cells = axis == 0 ? cfg->cols : cfg->rows;
    for (int i = 0; i < cells; i++) {
        double s = cellStart(a, cells, i, gap);
        addLine(out, &n, maxEdge ? s + cellSize(a, cells, 1, gap) : s, probe, 1.0);
    }
    if (cfg->windows) {
        for (int i = 0; i < count; i++) {
            if (!areNeighbours(win, others[i], axis)) continue;
            Span o = spanOf(others[i], axis);
            addLine(out, &n, maxEdge ? o.lo - gap : o.hi + gap, probe, 1.0);
            addLine(out, &n, maxEdge ? o.hi : o.lo, probe, 0.7);
        }
    }
    return n;
}

static double probeValue(int probe, double lo, double hi) {
    return probe == LCPProbeMin ? lo : (probe == LCPProbeMax ? hi : (lo + hi) / 2);
}

double LCPMagnetUpdate(LCPMagnet *m, double lo, double hi, const LCPLine *lines, int count, double strength, bool mayEngage) {
    static const int kProbes[3] = { LCPProbeMin, LCPProbeMax, LCPProbeMid };
    if (strength <= 0) { m->locked = false; return 0; }

    double heldDistance = INFINITY;
    if (m->locked) {
        bool exists = false;
        for (int i = 0; i < count; i++) {
            if (fabs(lines[i].at - m->at) < 0.5 && (lines[i].probes & m->probe)) { exists = true; break; }
        }
        heldDistance = fabs(m->at - probeValue(m->probe, lo, hi));
        // Letting go takes more travel than grabbing did, so an edge never flickers on its line
        if (!exists || heldDistance > strength * 1.5) m->locked = false;
    }

    double best = m->locked ? heldDistance : INFINITY;
    if (mayEngage) {
        for (int i = 0; i < count; i++) {
            for (int p = 0; p < 3; p++) {
                if (!(lines[i].probes & kProbes[p])) continue;
                double d = fabs(lines[i].at - probeValue(kProbes[p], lo, hi));
                if (d > strength * lines[i].reach || d >= best - (m->locked ? 2 : 0)) continue;
                best = d;
                m->locked = true;
                m->at = lines[i].at;
                m->probe = kProbes[p];
            }
        }
    }
    return m->locked ? m->at - probeValue(m->probe, lo, hi) : 0;
}

#pragma mark - Zones

LCPZone LCPZoneAt(LCPRect s, LCPRect a, double px, double py, bool corners, LCPTopAction top) {
    const double side = 26;
    bool portrait = s.h >= s.w;
    bool left = px <= s.x + side, right = px >= s.x + s.w - side;
    if (left || right) {
        double corner = fmin(s.h * 0.2, 150);
        if (corners && py <= a.y + corner) return left ? LCPZoneTopLeft : LCPZoneTopRight;
        if (corners && py >= a.y + a.h - corner) return left ? LCPZoneBottomLeft : LCPZoneBottomRight;
        return left ? LCPZoneLeft : LCPZoneRight;
    }
    // The finger holds the title bar, so a window resting at the top must not count as "dragged to the top"
    if (py <= a.y + 8 && top != LCPTopOff) {
        if (top == LCPTopFull || (top == LCPTopAuto && !portrait)) return LCPZoneFull;
        return LCPZoneTop;
    }
    if (py >= a.y + a.h - 36) return LCPZoneBottom;
    return LCPZoneNone;
}

LCPRect LCPZoneNorm(LCPZone z) {
    switch (z) {
        case LCPZoneLeft:        return LCPRectMake(0, 0, 0.5, 1);
        case LCPZoneRight:       return LCPRectMake(0.5, 0, 0.5, 1);
        case LCPZoneTop:         return LCPRectMake(0, 0, 1, 0.5);
        case LCPZoneBottom:      return LCPRectMake(0, 0.5, 1, 0.5);
        case LCPZoneTopLeft:     return LCPRectMake(0, 0, 0.5, 0.5);
        case LCPZoneTopRight:    return LCPRectMake(0.5, 0, 0.5, 0.5);
        case LCPZoneBottomLeft:  return LCPRectMake(0, 0.5, 0.5, 0.5);
        case LCPZoneBottomRight: return LCPRectMake(0.5, 0.5, 0.5, 0.5);
        default:                 return LCPRectMake(0, 0, 1, 1);
    }
}

void LCPProject(double *px, double *py, double vx, double vy, LCPRect s) {
    const double t = 0.18; // seconds of coasting
    *px = clampd(*px + vx * t, s.x, s.x + s.w);
    *py = clampd(*py + vy * t, s.y, s.y + s.h);
}

LCPRect LCPFillFree(LCPZone zone, const LCPRect *o, int count) {
    LCPRect r = LCPZoneNorm(zone);
    const double e = 0.02;
    if (zone < LCPZoneLeft || zone > LCPZoneBottom) return r;
    bool horizontal = zone == LCPZoneLeft || zone == LCPZoneRight;
    // The facing side must be covered completely by windows that share one straight edge
    double split = -1, covered = 0;
    for (int i = 0; i < count; i++) {
        double lo = horizontal ? o[i].x : o[i].y, size = horizontal ? o[i].w : o[i].h;
        double across = horizontal ? o[i].h : o[i].w;
        bool facing = (zone == LCPZoneLeft || zone == LCPZoneTop) ? fabs(lo + size - 1) < e : fabs(lo) < e;
        if (!facing || size > 0.85) continue;
        double at = (zone == LCPZoneLeft || zone == LCPZoneTop) ? lo : lo + size;
        if (split < 0) split = at;
        else if (fabs(split - at) > e) return r;
        covered += across;
    }
    if (split < 0.18 || split > 0.82 || covered < 1 - 2 * e || covered > 1 + 2 * e) return r;
    switch (zone) {
        case LCPZoneLeft:  return LCPRectMake(0, 0, split, 1);
        case LCPZoneRight: return LCPRectMake(split, 0, 1 - split, 1);
        case LCPZoneTop:   return LCPRectMake(0, 0, 1, split);
        default:           return LCPRectMake(0, split, 1, 1 - split);
    }
}

#pragma mark - Layouts

const char *LCPLayoutName(LCPLayout l) {
    switch (l) {
        case LCPLayoutColumns2:   return "Side by side";
        case LCPLayoutRows2:      return "Stacked";
        case LCPLayoutColumns3:   return "Three columns";
        case LCPLayoutRows3:      return "Three rows";
        case LCPLayoutTwoOne:     return "Two thirds + one third";
        case LCPLayoutOneTwo:     return "One third + two thirds";
        case LCPLayoutMainStack:  return "Main + stack";
        case LCPLayoutQuarters:   return "Quarters";
        case LCPLayoutColumns4:   return "Four columns";
        case LCPLayoutNinths:     return "3 × 3";
        case LCPLayoutSixteenths: return "4 × 4";
        default:                  return "Custom grid";
    }
}

static int grid(int cols, int rows, LCPRect *out) {
    int n = 0;
    for (int r = 0; r < rows; r++)
        for (int c = 0; c < cols && n < LCP_MAX_CELLS; c++)
            out[n++] = LCPRectMake((double)c / cols, (double)r / rows, 1.0 / cols, 1.0 / rows);
    return n;
}

int LCPLayoutCells(LCPLayout l, LCPRect area, int cc, int cr, LCPRect *out) {
    bool portrait = area.h > area.w;
    const double t = 1.0 / 3.0;
    switch (l) {
        case LCPLayoutColumns2:   return grid(2, 1, out);
        case LCPLayoutRows2:      return grid(1, 2, out);
        case LCPLayoutColumns3:   return grid(3, 1, out);
        case LCPLayoutRows3:      return grid(1, 3, out);
        case LCPLayoutTwoOne:
            out[0] = portrait ? LCPRectMake(0, 0, 1, 2 * t) : LCPRectMake(0, 0, 2 * t, 1);
            out[1] = portrait ? LCPRectMake(0, 2 * t, 1, t) : LCPRectMake(2 * t, 0, t, 1);
            return 2;
        case LCPLayoutOneTwo:
            out[0] = portrait ? LCPRectMake(0, 0, 1, t) : LCPRectMake(0, 0, t, 1);
            out[1] = portrait ? LCPRectMake(0, t, 1, 2 * t) : LCPRectMake(t, 0, 2 * t, 1);
            return 2;
        case LCPLayoutMainStack:
            if (portrait) {
                out[0] = LCPRectMake(0, 0, 1, 0.6);
                out[1] = LCPRectMake(0, 0.6, 0.5, 0.4);
                out[2] = LCPRectMake(0.5, 0.6, 0.5, 0.4);
            } else {
                out[0] = LCPRectMake(0, 0, 0.6, 1);
                out[1] = LCPRectMake(0.6, 0, 0.4, 0.5);
                out[2] = LCPRectMake(0.6, 0.5, 0.4, 0.5);
            }
            return 3;
        case LCPLayoutQuarters:   return grid(2, 2, out);
        case LCPLayoutColumns4:   return grid(4, 1, out);
        case LCPLayoutNinths:     return grid(3, 3, out);
        case LCPLayoutSixteenths: return grid(4, 4, out);
        default:
            cc = cc < 1 ? 1 : (cc > 8 ? 8 : cc);
            cr = cr < 1 ? 1 : (cr > 8 ? 8 : cr);
            return grid(cc, cr, out);
    }
}

// Splits [from, from + size) into n rows of the given column count; the last row shares its width evenly
static void fillGrid(LCPRect box, int n, int cols, LCPRect *out) {
    int rows = (n + cols - 1) / cols;
    for (int i = 0; i < n; i++) {
        int r = i / cols, inRow = (r == rows - 1) ? n - r * cols : cols, c = i - r * cols;
        out[i] = LCPRectMake(box.x + box.w * c / inRow, box.y + box.h * r / rows, box.w / inRow, box.h / rows);
    }
}

static int bestColumns(LCPRect area, LCPRect box, int n) {
    int best = 1;
    double bestScore = INFINITY;
    for (int cols = 1; cols <= n && cols <= 8; cols++) {
        int rows = (n + cols - 1) / cols;
        double aspect = (area.w * box.w / cols) / (area.h * box.h / rows);
        double score = fabs(log(aspect / 0.66)) + 0.12 * (rows * cols - n); // phone-shaped cells, few holes
        if (score < bestScore) { bestScore = score; best = cols; }
    }
    return best;
}

void LCPTile(LCPRect area, int n, LCPTileStyle style, double ratio, LCPRect *out) {
    if (n <= 0) return;
    LCPRect all = LCPRectMake(0, 0, 1, 1);
    switch (style) {
        case LCPTileColumns: fillGrid(all, n, n, out); return;
        case LCPTileRows:    fillGrid(all, n, 1, out); return;
        case LCPTileMain: {
            if (n == 1) { out[0] = all; return; }
            ratio = clampd(ratio, 0.3, 0.8);
            bool portrait = area.h > area.w;
            out[0] = portrait ? LCPRectMake(0, 0, 1, ratio) : LCPRectMake(0, 0, ratio, 1);
            LCPRect rest = portrait ? LCPRectMake(0, ratio, 1, 1 - ratio) : LCPRectMake(ratio, 0, 1 - ratio, 1);
            fillGrid(rest, n - 1, bestColumns(area, rest, n - 1), out + 1);
            return;
        }
        case LCPTileCascade: {
            double w = 0.78, h = area.h > area.w ? 0.62 : 0.78;
            double step = n > 1 ? fmin(0.07, (1 - fmax(w, h)) / (n - 1)) : 0;
            for (int i = 0; i < n; i++) out[i] = LCPRectMake(step * i, step * i, w, h);
            return;
        }
        default: fillGrid(all, n, bestColumns(area, all, n), out); return;
    }
}

LCPRect LCPNearestCell(LCPRect n, int cols, int rows) {
    double l = clampd(round(n.x * cols), 0, cols - 1), r = clampd(round((n.x + n.w) * cols), l + 1, cols);
    double t = clampd(round(n.y * rows), 0, rows - 1), b = clampd(round((n.y + n.h) * rows), t + 1, rows);
    return LCPRectMake(l / cols, t / rows, (r - l) / cols, (b - t) / rows);
}

// nearest i/d with d <= 4 (or the grid), in normalized space; returns the distance in points
static double nearestStop(double v, double points, int cells, double *out) {
    double best = INFINITY;
    for (int d = 1; d <= 4; d++) {
        for (int i = 0; i <= d; i++) {
            double dist = fabs(v - (double)i / d) * points;
            if (dist < best) { best = dist; *out = (double)i / d; }
        }
    }
    for (int i = 0; cells > 0 && i <= cells; i++) {
        double dist = fabs(v - (double)i / cells) * points;
        if (dist < best) { best = dist; *out = (double)i / cells; }
    }
    return best;
}

LCPRect LCPSettle(LCPRect area, LCPRect frame, const LCPSnapConfig *cfg, int moved, double tol, bool *placed) {
    LCPRect n = LCPNormalize(area, frame, cfg->gap);
    if (cfg->cols > 0 && cfg->rows > 0) {
        *placed = true;
        return LCPNearestCell(n, cfg->cols, cfg->rows);
    }
    double v[4] = { n.x, n.x + n.w, n.y, n.y + n.h }, stop[4];
    static const int kEdge[4] = { LCPEdgeLeft, LCPEdgeRight, LCPEdgeTop, LCPEdgeBottom };
    int on = 0;
    for (int i = 0; i < 4; i++) {
        double size = i < 2 ? area.w - cfg->gap : area.h - cfg->gap;
        stop[i] = v[i];
        double d = nearestStop(v[i], size, 0, &stop[i]);
        // edges that were not dragged only count when they already sit exactly on a stop
        double allowed = (moved & kEdge[i]) ? tol : 2.0;
        if (cfg->fractions && d <= allowed) on++;
        else stop[i] = v[i];
    }
    *placed = on == 4 && stop[1] - stop[0] > 0.1 && stop[3] - stop[2] > 0.05;
    if (!*placed) return n;
    return LCPRectMake(stop[0], stop[2], stop[1] - stop[0], stop[3] - stop[2]);
}

#pragma mark - Linked resizing

static double edgeOf(LCPRect r, int edge) {
    switch (edge) {
        case LCPEdgeLeft:  return r.x;
        case LCPEdgeRight: return r.x + r.w;
        case LCPEdgeTop:   return r.y;
        default:           return r.y + r.h;
    }
}

static int oppositeEdge(int edge) {
    switch (edge) {
        case LCPEdgeLeft:  return LCPEdgeRight;
        case LCPEdgeRight: return LCPEdgeLeft;
        case LCPEdgeTop:   return LCPEdgeBottom;
        default:           return LCPEdgeTop;
    }
}

int LCPFindLinks(const LCPRect *f, int count, int self, int edge, double gap, LCPLinkRole *roles) {
    const double tol = 6;
    int axis = (edge == LCPEdgeLeft || edge == LCPEdgeRight) ? 0 : 1, found = 0;
    double sign = (edge == LCPEdgeRight || edge == LCPEdgeBottom) ? 1 : -1;
    double line = edgeOf(f[self], edge);
    for (int i = 0; i < count; i++) roles[i] = LCPLinkNone;
    roles[self] = LCPLinkSame;
    // Spread along the line: a window joins when it touches the line and overlaps one already joined from the other side
    bool changed = true;
    while (changed) {
        changed = false;
        for (int i = 0; i < count; i++) {
            if (roles[i] != LCPLinkNone) continue;
            bool same = fabs(edgeOf(f[i], edge) - line) <= tol;
            bool opposite = fabs(edgeOf(f[i], oppositeEdge(edge)) - (line + sign * gap)) <= tol;
            if (!same && !opposite) continue;
            LCPLinkRole role = opposite ? LCPLinkOpposite : LCPLinkSame;
            for (int j = 0; j < count; j++) {
                if (roles[j] == LCPLinkNone || roles[j] == role) continue;
                Span p = spanOf(f[i], 1 - axis), q = spanOf(f[j], 1 - axis);
                if (fmin(p.hi, q.hi) - fmax(p.lo, q.lo) > 8) {
                    roles[i] = role;
                    found++;
                    changed = true;
                    break;
                }
            }
        }
    }
    return found;
}

void LCPMoveEdge(LCPRect *r, int edge, double at, double minSide) {
    double right = r->x + r->w, bottom = r->y + r->h;
    switch (edge) {
        case LCPEdgeLeft:   r->x = fmin(at, right - minSide); r->w = right - r->x; break;
        case LCPEdgeRight:  r->w = fmax(minSide, at - r->x); break;
        case LCPEdgeTop:    r->y = fmin(at, bottom - minSide); r->h = bottom - r->y; break;
        case LCPEdgeBottom: r->h = fmax(minSide, at - r->y); break;
    }
}

void LCPApplyLinked(LCPRect *f, int count, int self, int edge, double at, double gap, const LCPLinkRole *roles, double minSide) {
    (void)self;
    double sign = (edge == LCPEdgeRight || edge == LCPEdgeBottom) ? 1 : -1;
    int other = oppositeEdge(edge);
    // First limit the position so that everybody keeps the minimum size, then move all of them to the same line
    for (int i = 0; i < count; i++) {
        if (roles[i] == LCPLinkSame) {
            double anchor = edgeOf(f[i], other);
            at = sign > 0 ? fmax(at, anchor + minSide) : fmin(at, anchor - minSide);
        }
    }
    for (int i = 0; i < count; i++) {
        if (roles[i] == LCPLinkOpposite) {
            double anchor = edgeOf(f[i], edge) - sign * gap;
            at = sign > 0 ? fmin(at, anchor - minSide) : fmax(at, anchor + minSide);
        }
    }
    for (int i = 0; i < count; i++) {
        if (roles[i] == LCPLinkSame) LCPMoveEdge(&f[i], edge, at, minSide);
        else if (roles[i] == LCPLinkOpposite) LCPMoveEdge(&f[i], other, at + sign * gap, minSide);
    }
}
