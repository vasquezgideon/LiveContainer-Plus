//
//  LCPlusSnapEngine.h — LiveContainer Plus
//  Window geometry only: no UIKit, no state outside the structs passed in. tests/snap_engine_test.c covers it.
//
//  Two coordinate spaces are used:
//    points      frames inside the window host view
//    normalized  fractions of the work area with the window gap taken out, so {0, 0, 0.5, 1} is "left half" for every
//                screen size, orientation and gap. Placed windows are remembered this way.
//
#ifndef LCPlusSnapEngine_h
#define LCPlusSnapEngine_h

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct { double x, y, w, h; } LCPRect;

enum { LCPEdgeLeft = 1, LCPEdgeRight = 2, LCPEdgeTop = 4, LCPEdgeBottom = 8 };
enum { LCPProbeMin = 1, LCPProbeMax = 2, LCPProbeMid = 4 };

#define LCP_MAX_LINES 256
#define LCP_MAX_CELLS 64
#define LCP_MIN_SIDE 80.0

LCPRect LCPRectMake(double x, double y, double w, double h);
bool LCPRectNear(LCPRect a, LCPRect b, double tolerance);

// points <-> normalized
LCPRect LCPNormalize(LCPRect area, LCPRect frame, double gap);
LCPRect LCPDenormalize(LCPRect area, LCPRect norm, double gap);

#pragma mark Magnet

// A position a window edge can stick to. probes: which edges of the moving window it attracts. reach scales the
// engage distance (1 = full strength).
typedef struct { double at; int probes; double reach; } LCPLine;

// One per axis; keeps an edge on its line until it is pulled away on purpose.
typedef struct { bool locked; double at; int probe; } LCPMagnet;

typedef struct {
    double gap;
    double strength;        // engage distance in points, 0 = off
    bool edges, center, windows, fractions;
    int cols, rows;         // snap grid, 0 = off
} LCPSnapConfig;

int LCPMoveLines(LCPRect area, LCPRect win, const LCPRect *others, int count, const LCPSnapConfig *cfg, int axis, LCPLine *out);
int LCPResizeLines(LCPRect area, LCPRect win, const LCPRect *others, int count, const LCPSnapConfig *cfg, int edge, LCPLine *out);

// Returns the correction to add to the raw position. lo/hi are the raw min/max edges on this axis. mayEngage = false
// while the finger moves fast: a held line is kept, but no new one grabs the window.
double LCPMagnetUpdate(LCPMagnet *m, double lo, double hi, const LCPLine *lines, int count, double strength, bool mayEngage);

#pragma mark Zones

typedef enum {
    LCPZoneNone = 0, LCPZoneLeft, LCPZoneRight, LCPZoneTop, LCPZoneBottom,
    LCPZoneTopLeft, LCPZoneTopRight, LCPZoneBottomLeft, LCPZoneBottomRight, LCPZoneFull
} LCPZone;

typedef enum { LCPTopAuto = 0, LCPTopFull, LCPTopHalf, LCPTopOff } LCPTopAction;

LCPZone LCPZoneAt(LCPRect screen, LCPRect area, double px, double py, bool corners, LCPTopAction top);
LCPRect LCPZoneNorm(LCPZone zone);
// Where the finger would come to rest after a flick
void LCPProject(double *px, double *py, double vx, double vy, LCPRect screen);
// Grows or shrinks a half so it exactly fills what the windows on the other side leave free
LCPRect LCPFillFree(LCPZone zone, const LCPRect *othersNorm, int count);

#pragma mark Layouts

typedef enum {
    LCPLayoutColumns2 = 0, LCPLayoutRows2, LCPLayoutColumns3, LCPLayoutRows3, LCPLayoutTwoOne, LCPLayoutOneTwo,
    LCPLayoutMainStack, LCPLayoutQuarters, LCPLayoutColumns4, LCPLayoutNinths, LCPLayoutSixteenths, LCPLayoutCustom,
    LCPLayoutCount
} LCPLayout;

const char *LCPLayoutName(LCPLayout layout);
int LCPLayoutCells(LCPLayout layout, LCPRect area, int customCols, int customRows, LCPRect *outNorm);

typedef enum { LCPTileAuto = 0, LCPTileColumns, LCPTileRows, LCPTileMain, LCPTileCascade } LCPTileStyle;
// Normalized frames for n windows (cascade is floating, so the caller must not treat it as placed)
void LCPTile(LCPRect area, int n, LCPTileStyle style, double mainRatio, LCPRect *outNorm);

LCPRect LCPNearestCell(LCPRect norm, int cols, int rows);
// A window that looks like a half, third or quarter becomes exactly that (each side checked on its own)
LCPRect LCPSettle(LCPRect area, LCPRect frame, const LCPSnapConfig *cfg, int movedEdges, double tolerance, bool *placed);

#pragma mark Linked resizing

typedef enum { LCPLinkNone = 0, LCPLinkSame, LCPLinkOpposite } LCPLinkRole;

// Windows that share the dragged edge. roles[i]: Same = its same edge is on the line, Opposite = its facing edge is.
int LCPFindLinks(const LCPRect *frames, int count, int self, int edge, double gap, LCPLinkRole *roles);
// Applies a new edge position to the dragged window and everything linked to it; no window gets smaller than the minimum
void LCPApplyLinked(LCPRect *frames, int count, int self, int edge, double position, double gap, const LCPLinkRole *roles, double minSide);
void LCPMoveEdge(LCPRect *r, int edge, double position, double minSide);

#ifdef __cplusplus
}
#endif
#endif
