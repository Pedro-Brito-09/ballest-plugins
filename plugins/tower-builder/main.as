// Tower Builder: a kit for tower climbs in the track editor, in a tab of its own in the editor's left panel.
//
// A map can hold any number of towers. A tower is a chain of floors: cube-shaped stages (100 studs = 5000 across and
// tall by default) of obstacles to climb. Floor 1 stands on the water; every floor after it is joined to the one
// before it on one face: above it (the usual way up), or beside it to the east, west, north or south, so a tower can
// wander sideways like the wackier towers do. Where two floors meet the face is left open; every other face gets the
// floor's own frame:
//   * hollow shaft: a wall on each side (one of them glass if you like),
//   * open frame: a pillar at each corner and a rim along the top of each closed side,
//   * no frame: nothing but its bottom, if it has one.
// A floor has a solid bottom when you want one (floor 1 always starts with one, and so does a floor joined sideways),
// and its own colour (a rainbow up the tower by default).
//
// The plugin keeps each map's towers (saved per map) and can, for the current floor of the current tower:
//   * change its style, glass side, colour or bottom, and rebuild its frame,
//   * add a floor after it in any direction, change the direction it joins on, or delete it: the floors after it move
//     along, and the frames where floors meet or part are rebuilt,
//   * select its pieces (yours, or with its frame), move the selection to it, copy its pieces to the next floor,
//   * move the whole tower, and select its walls or ground to paint,
//   * draw guides, and in a test run show which floor the ball is in and the highest it reached.
//
// Pieces are BP_Prim_Cube (1000 units at scale 1, pivot at the bottom centre), painted from the editor's own material
// library, and the editor's flat glass plane for glass; placed the way the palette places a piece (Editor::PlacePieces),
// one step of the editor's history per action.

[Setting name="Show floor guides" description="Outline the current tower's floors in the editor, the current floor brighter"]
bool ShowGuides = true;

[Setting name="Follow selection" description="Selecting a piece inside a tower makes its tower and floor the current ones"]
bool FollowSelection = true;

[Setting name="Floor counter in test runs" description="While test running, show which floor of the current tower the ball is in and the highest reached"]
bool TestCounter = true;

[Setting name="Water height" description="The height (z) of the water's surface in the editor's arena: a tower's first floor is built right on top of it"]
float WaterHeight = 127;

const string CUBE = "/Game/LevelEditor/PackageAssets/MultiplayerLevelEditor/ExampleObjects/BallestPieces/BP_Prim_Cube.BP_Prim_Cube_C";
const string MESH = "/Game/Art/GreyBoxing/_GENERATED/PC/Box_C559BEB3.Box_C559BEB3";
const double CUBE_SIZE = 1000;
// Glass is the editor's own flat glass plane (its library has no glass material to paint a cube with): 10 thick, 300
// wide and 200 tall at scale 1, its pivot at the bottom centre like the cube's (measured), in the game's hex glass.
const string GLASS_PIECE = "/Game/LevelEditor/PackageAssets/BallestAssets/MaterialUpdatePieces/MP_FlatGlassPlane.MP_FlatGlassPlane_C";
const double GLASS_THICK = 10, GLASS_WIDE = 300, GLASS_TALL = 200;
const string GLASS_LOOK = "MI_GlassHexV2";
const double PI = 3.14159265358979;
const double MARGIN = 60;           // round a floor's box, still "in" it
const double SLAB = 100;            // a bottom's thickness
const double RIM = 60;              // an open frame's rim height
const string TEMP_COPY = "towerbuilder-copy";

const int OBSTACLE = -1, GROUND_KIND = 0, WALL = 1, RIM_KIND = 2, GLASS_KIND = 3;

const int SHAFT = 0, OPEN = 1, NO_FRAME = 2;
const array<string> STYLE_NAMES = {"hollow shaft", "open frame", "no frame"};

// How a floor joins the one before it: 0 above it, or beside it on side (direction - 1): 0 east (+x), 1 north (+y),
// 2 west (-x), 3 south (-y).
const int UP = 0;
const array<string> DIRECTION_NAMES = {"up", "east", "north", "west", "south", "down"};
const int DOWN = 5;
bool Sideways(int direction) { return direction >= 1 && direction <= 4; }

// The glass dropdown: no glass, or a side.
const array<string> GLASS_NAMES = {"none", "east", "north", "west", "south"};

double GroundTop()
{
    return WaterHeight + SLAB;
}

// --- materials -------------------------------------------------------------------------------------------------------

class Material
{
    string name, path;
    Material() {}
    Material(const string &in n, const string &in p) { name = n; path = p; }
}

// Materials the game's own pieces use (from workshop maps).
array<Material> MATERIALS = {
    Material("white", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_White_Smooth.MI_Env_White_Smooth"),
    Material("dark", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Dark_Smooth.MI_Env_Dark_Smooth"),
    Material("red", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Red_Smooth.MI_Env_Red_Smooth"),
    Material("blue", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Blue_Smooth.MI_Env_Blue_Smooth"),
    Material("wine", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Wine_Smooth.MI_Env_Wine_Smooth"),
    Material("purple", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Purple_Smooth.MI_Env_Purple_Smooth"),
    Material("concrete", "/Game/Art/Materials/Masters/MI_Concrete.MI_Concrete"),
    Material("copper", "/Game/Art/Materials/Environment/Materials/Instances/MI_Env_Copper.MI_Env_Copper"),
    Material("orange", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Orange_Smooth.MI_Env_Orange_Smooth"),
    Material("yellow", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Yellow_Smooth.MI_Env_Yellow_Smooth"),
    Material("lime", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_Lime_Smooth.MI_Env_Lime_Smooth"),
    Material("sky blue", "/Game/Art/Materials/Environment/Materials/Instances_2/MI_Env_SkyBlue_Smooth.MI_Env_SkyBlue_Smooth"),
    Material("glass", "/Game/Art/Materials/Masters/M_Glass.M_Glass")
};

const int GLASS_MATERIAL = 12;
const int BASIC_MATERIALS = 13;     // the list above; the editor's own library's are added after them (LoadPalette)

// The swatch colour of each material (MATERIALS index): the basic ones by eye, the library's as its panel shows them.
array<array<float>> materialColours = {
    {0.92f, 0.92f, 0.92f, 1.0f}, {0.05f, 0.05f, 0.06f, 1.0f}, {0.78f, 0.07f, 0.06f, 1.0f}, {0.05f, 0.18f, 0.66f, 1.0f},
    {0.36f, 0.03f, 0.08f, 1.0f}, {0.36f, 0.1f, 0.62f, 1.0f}, {0.55f, 0.55f, 0.52f, 1.0f}, {0.68f, 0.32f, 0.12f, 1.0f},
    {0.95f, 0.38f, 0.04f, 1.0f}, {0.96f, 0.76f, 0.06f, 1.0f}, {0.48f, 0.84f, 0.06f, 1.0f}, {0.36f, 0.68f, 0.92f, 1.0f},
    {0.7f, 0.86f, 0.92f, 0.45f}};

// The picker's categories: "basic" (the list above), then the library's, each with its materials (MATERIALS indices).
array<string> categoryNames = {"basic"};
array<array<int>> categoryMaterials = {{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}};
array<string> materialPreviews;   // each material's preview picture (the library's), "" until known
array<string> materialSurfaces;   // a texture it draws with (grey maps: shown tinted with its colour), "" if none
array<string> materialBumpMaps;   // its normal map, "" if none (the tiled finish's lines are only there)
bool paletteLoaded = false;
double paletteTriedAt = -10;

// A material by its path: the one already listed, or a new one named after its asset.
int MaterialIndex(const string &in materialPath)
{
    for (uint m = 0; m < MATERIALS.length(); m++)
        if (MATERIALS[m].path == materialPath)
            return int(m);
    MATERIALS.insertLast(Material(MaterialTitle(materialPath), materialPath));
    array<float> grey = {0.5f, 0.5f, 0.5f, 1.0f};
    materialColours.insertLast(grey);
    return int(MATERIALS.length()) - 1;
}

// A-Z as a-z (the script's strings have no lower case of their own).
string Lower(const string &in text)
{
    string result = text;
    for (uint i = 0; i < result.length(); i++)
        if (result[i] >= 65 && result[i] <= 90)
            result[i] = uint8(result[i] + 32);
    return result;
}

// "/Game/.../MI_Env_Red_Glossy.MI_Env_Red_Glossy" -> "red glossy"
string MaterialTitle(const string &in materialPath)
{
    string name = materialPath;
    int dot = name.findLast(".");
    if (dot >= 0)
        name = name.substr(dot + 1);
    array<string>@ words = name.split("_");
    string title;
    for (uint i = 0; i < words.length(); i++)
    {
        string w = words[i];
        if (w == "" || w == "MI" || w == "M" || w == "Env" || w == "Mat" || w == "Inst")
            continue;
        title += (title == "" ? "" : " ") + Lower(w);
    }
    return title == "" ? name : title;
}

// The editor's library (its Details panel's categories and colours), once it can be read.
void LoadPalette()
{
    if (paletteLoaded || Host::Time() - paletteTriedAt < 2)
        return;
    paletteTriedAt = Host::Time();
    array<string>@ lines = Editor::PaletteMaterials();
    if (lines.length() == 0)
        return;
    for (uint i = 0; i < lines.length(); i++)
    {
        array<string>@ f = lines[i].split("|");
        if (f.length() < 5)
            continue;
        int m = MaterialIndex(f[1]);
        if (f.length() >= 6 && f[5] != "")
        {
            if (int(materialPreviews.length()) <= m)
                materialPreviews.resize(m + 1);
            if (materialPreviews[m] == "")
                materialPreviews[m] = f[5];
        }
        if (f.length() >= 8 && f[7] != "")
        {
            if (int(materialBumpMaps.length()) <= m)
                materialBumpMaps.resize(m + 1);
            if (materialBumpMaps[m] == "")
                materialBumpMaps[m] = f[7];
        }
        if (f.length() >= 7 && f[6] != "")
        {
            if (int(materialSurfaces.length()) <= m)
                materialSurfaces.resize(m + 1);
            if (materialSurfaces[m] == "")
                materialSurfaces[m] = f[6];
        }
        if (m >= BASIC_MATERIALS)
        {
            array<float> c = {float(parseFloat(f[2])), float(parseFloat(f[3])), float(parseFloat(f[4])), 1.0f};
            materialColours[m] = c;
        }
        int category = categoryNames.find(f[0]);
        if (category < 0)
        {
            categoryNames.insertLast(f[0]);
            array<int> none;
            categoryMaterials.insertLast(none);
            category = int(categoryNames.length()) - 1;
        }
        if (categoryMaterials[category].find(m) < 0)
            categoryMaterials[category].insertLast(m);
    }
    // one texture per category: the one most of its materials draw with. They share the finish and only the colour
    // differs, but not all of them name the same texture (some name another grain, some only their bumps), and
    // swatches of one finish looking different only confused
    for (uint c = 1; c < categoryMaterials.length(); c++)
    {
        // (a bump map, "bump:<path>", counts only when no material of the category has a real surface)
        bool anyReal = false;
        for (uint i = 0; i < categoryMaterials[c].length(); i++)
        {
            int m = categoryMaterials[c][i];
            if (m < int(materialSurfaces.length()) && materialSurfaces[m] != "" && materialSurfaces[m].substr(0, 5) != "bump:")
                anyReal = true;
        }
        array<string> seen;
        array<int> counts;
        for (uint i = 0; i < categoryMaterials[c].length(); i++)
        {
            int m = categoryMaterials[c][i];
            string surface = m < int(materialSurfaces.length()) ? materialSurfaces[m] : "";
            if (surface == "" || (anyReal && surface.substr(0, 5) == "bump:"))
                continue;
            int at = seen.find(surface);
            if (at < 0)
            {
                seen.insertLast(surface);
                counts.insertLast(1);
            }
            else
                counts[at]++;
        }
        if (seen.length() == 0)
            continue;
        uint most = 0;
        for (uint i = 1; i < seen.length(); i++)
            if (counts[i] > counts[most])
                most = i;
        for (uint i = 0; i < categoryMaterials[c].length(); i++)
        {
            int m = categoryMaterials[c][i];
            if (int(materialSurfaces.length()) <= m)
                materialSurfaces.resize(m + 1);
            materialSurfaces[m] = seen[most];
        }
    }
    // the tiled finish: its lines are in its bump map (its surface texture is the same as rough's and glossy's), so
    // its swatches show the bump map, the one most of its materials use (its colours aren't true: it's bump data)
    for (uint c = 1; c < categoryMaterials.length(); c++)
    {
        if (Lower(categoryNames[c]).findFirst("til") < 0)
            continue;
        array<string> seen;
        array<int> counts;
        for (uint i = 0; i < categoryMaterials[c].length(); i++)
        {
            int m = categoryMaterials[c][i];
            string bump = m < int(materialBumpMaps.length()) ? materialBumpMaps[m] : "";
            if (bump == "")
                continue;
            int at = seen.find(bump);
            if (at < 0)
            {
                seen.insertLast(bump);
                counts.insertLast(1);
            }
            else
                counts[at]++;
        }
        if (seen.length() == 0)
            continue;
        uint most = 0;
        for (uint i = 1; i < seen.length(); i++)
            if (counts[i] > counts[most])
                most = i;
        // shown grey (Editor::GreyTexture: the normal map's grooves dark, flat light), so its colour tints true
        string grey = Editor::GreyTexture(seen[most], true);
        for (uint i = 0; i < categoryMaterials[c].length(); i++)
        {
            int m = categoryMaterials[c][i];
            if (int(materialSurfaces.length()) <= m)
                materialSurfaces.resize(m + 1);
            materialSurfaces[m] = grey != "" ? grey : seen[most];
        }
    }
    // which texture each category shows (in the log, to check against the game)
    for (uint c = 1; c < categoryMaterials.length(); c++)
    {
        int first = categoryMaterials[c].length() > 0 ? categoryMaterials[c][0] : -1;
        string shown = first >= 0 && first < int(materialSurfaces.length()) ? materialSurfaces[first] : "";
        Log::Info("  " + categoryNames[c] + ": " + (shown == "" ? "no texture" : shown));
    }
    // shown as the picture it is
    for (uint m = 0; m < materialSurfaces.length(); m++)
        if (materialSurfaces[m].substr(0, 5) == "bump:")
            materialSurfaces[m] = materialSurfaces[m].substr(5);
    paletteLoaded = true;
    materialBox.ClearOptions();
    for (uint c = 0; c < categoryNames.length(); c++)
        materialBox.AddOption(categoryNames[c]);
    ShowSwatches();
    Log::Info("the editor's material library: " + (categoryNames.length() - 1) + " categories, " +
              (MATERIALS.length() - BASIC_MATERIALS) + " more materials");
}
// A colour per floor, bottom up: red, orange, yellow, lime, sky blue, blue, purple, wine, white, dark (then again).
const array<int> RAINBOW = {2, 8, 9, 10, 11, 3, 5, 4, 0, 1};

// --- towers and floors -----------------------------------------------------------------------------------------------

class Floor
{
    int direction = UP;     // how it joins the floor before it (floor 1: unused)
    int style = SHAFT;
    int glass = -1;         // the glass side, or -1
    int colour = 2;         // a MATERIALS index
    bool bottom = false;    // a solid bottom
    // moved by hand (its frame dragged in the editor): this floor stands that far from where the chain puts it, and
    // the next one has the opposite, so the floors after it stay where they are
    double mx = 0, my = 0, mz = 0;
    // turned (degrees) from the floor before it, about its own middle: by hand, or not at all. The floors after it
    // follow on from it as it stands (their offsets are along its sides).
    double turn = 0;
    // tilted (degrees, the game's pitch and roll) from the floor before it, as well as turned: by hand only. A tilted
    // floor never joins another (its faces don't line up); the floors after it follow on from it as it stands.
    double pitch = 0, roll = 0;
}

class Tower
{
    string name = "tower";
    double ox = 0, oy = 0, oz = 0;      // the middle of floor 1's bottom (its top face)
    double width = 5000;                // inside, wall to wall
    double height = 5000;               // per floor
    double wall = 100;
    // 1: rooms (from 0.17.0): each floor is a room width x width x height, its walls, bottom and ceiling built around
    // it on the outside with no corner pieces, and a floor's room touches the one before it. 0: the older frames
    // (floors a wall apart, walls with corners), kept for towers built before.
    int layout = 1;
    // turned about floor 1's middle (degrees): the floors are worked out unturned, as always, and turned onto the map
    // only where they meet it (placing and recognising pieces, moving them, finding a point's floor, the guides)
    double yaw = 0;
    array<Floor> floors;
}

// A point on the map in the tower's own (unturned) frame.
void FromMap(const Tower@ t, double x, double y, double &out lx, double &out ly)
{
    if (t.yaw == 0)
    {
        lx = x;
        ly = y;
        return;
    }
    double r = -t.yaw * PI / 180, c = Math::cos(r), sn = Math::sin(r);
    lx = t.ox + c * (x - t.ox) - sn * (y - t.oy);
    ly = t.oy + sn * (x - t.ox) + c * (y - t.oy);
}

// A move in the tower's own frame, as a move on the map.
void TurnMove(const Tower@ t, double dx, double dy, double &out mx, double &out my)
{
    double r = t.yaw * PI / 180, c = Math::cos(r), sn = Math::sin(r);
    mx = c * dx - sn * dy;
    my = sn * dx + c * dy;
}

bool Rooms(const Tower@ t) { return t.layout == 1; }

array<Tower> towers;
int cur = -1;               // the current tower, or -1 for none
int current = 0;            // its current floor

Tower@ T() { return towers[cur]; }

double Half(const Tower@ t) { return t.width / 2; }
double Outer(const Tower@ t) { return t.width / 2 + t.wall; }
// from one floor's middle to a neighbour's, sideways (rooms touch; older frames shared a wall between)
double Step(const Tower@ t) { return Rooms(t) ? t.width : t.width + t.wall; }

// Where floor k's middle is (x, y) and its base (z), following the chain from floor 1.
// Where floor k stands on the map (its middle and base) and how it is turned: each floor from the one before it,
// along that one's sides (its direction, then its offset from being moved by hand), then turned by its own turn.
// --- turns in three dimensions ----------------------------------------------------------------------------------------
// A rotation as a matrix: nine numbers, the turned X axis, then Y, then Z (a point turned is x X + y Y + z Z). From and
// to the game's pitch, yaw and roll as the engine does it (FRotationMatrix, FMatrix::Rotator).
array<double>@ RotMatrix(double pitch, double yaw, double roll)
{
    double p = pitch * PI / 180, y = yaw * PI / 180, r = roll * PI / 180;
    double cp = Math::cos(p), sp = Math::sin(p), cy = Math::cos(y), sy = Math::sin(y), cr = Math::cos(r), sr = Math::sin(r);
    array<double> m = {cp * cy, cp * sy, sp,
                       sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp,
                       -(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp};
    return m;
}

void ToRotator(const array<double>@ m, double &out pitch, double &out yaw, double &out roll)
{
    pitch = Math::atan2(m[2], Math::sqrt(m[0] * m[0] + m[1] * m[1])) * 180 / PI;
    yaw = Math::atan2(m[1], m[0]) * 180 / PI;
    // the Y axis of (pitch, yaw, 0), and how far the real Y and Z axes are turned about X from it
    double y = yaw * PI / 180;
    double ax = -Math::sin(y), ay = Math::cos(y);
    roll = Math::atan2(m[6] * ax + m[7] * ay, m[3] * ax + m[4] * ay) * 180 / PI;
    pitch = CleanAngle(pitch);
    yaw = CleanAngle(yaw);
    roll = CleanAngle(roll);
}

// (full precision: a hundredth of a degree is most of a unit across a floor, and the floors after add it up)
double CleanAngle(double degrees)
{
    double d = NormalYaw(degrees);
    return Math::abs(d) < 0.000001 ? 0 : d;
}

// An angle as saved: to a millionth of a degree.
string Ang(double degrees)
{
    return formatFloat(degrees, "", 0, 6);
}

// a * b: b's turn, then a's
array<double>@ MatMul(const array<double>@ a, const array<double>@ b)
{
    array<double> m(9);
    for (int col = 0; col < 3; col++)
        for (int row = 0; row < 3; row++)
            m[col * 3 + row] = a[row] * b[col * 3] + a[3 + row] * b[col * 3 + 1] + a[6 + row] * b[col * 3 + 2];
    return m;
}

array<double>@ MatT(const array<double>@ a)          // the turn back
{
    array<double> m = {a[0], a[3], a[6], a[1], a[4], a[7], a[2], a[5], a[8]};
    return m;
}

void MatApply(const array<double>@ m, double x, double y, double z, double &out ox, double &out oy, double &out oz)
{
    ox = m[0] * x + m[3] * y + m[6] * z;
    oy = m[1] * x + m[4] * y + m[7] * z;
    oz = m[2] * x + m[5] * y + m[8] * z;
}

// Where floor k stands on the map (its middle and base) and how it is turned: each floor from the one before it,
// along that one's sides (its direction, then its offset from being moved by hand), then turned by its own turn.
void PoseM(const Tower@ t, int k, double &out x, double &out y, double &out z, array<double>@ &out rot)
{
    x = t.ox;
    y = t.oy;
    z = t.oz;
    array<double>@ r = RotMatrix(0, t.yaw, 0);
    for (int i = 0; i <= k && i < int(t.floors.length()); i++)
    {
        const Floor@ f = t.floors[i];
        double dx = 0, dy = 0, dz = 0;
        if (i >= 1)
            Offset(t, f.direction, dx, dy, dz);
        double wx, wy, wz;
        MatApply(r, dx + f.mx, dy + f.my, dz + f.mz, wx, wy, wz);
        x += wx;
        y += wy;
        z += wz;
        if (f.turn != 0 || f.pitch != 0 || f.roll != 0)
            @r = MatMul(r, RotMatrix(f.pitch, f.turn, f.roll));
    }
    @rot = r;
}

// Positions are worked out in one floor's own frame (gRef: that floor, unturned, the others as they stand from it),
// or the tower's (-1). A floor's frame is worked out in its own, then turned onto the map (MapFrame).
int gRef = -1;

array<double>@ RefRot(const Tower@ t)
{
    if (gRef < 0 || gRef >= int(t.floors.length()))
        return RotMatrix(0, t.yaw, 0);
    double x, y, z;
    array<double>@ r;
    PoseM(t, gRef, x, y, z, r);
    return r;
}

// Whether floor j is turned like the frame positions are given in (or a quarter turn off): only then can its faces
// meet another floor's.
bool Aligned(const Tower@ t, int j)
{
    double x, y, z;
    array<double>@ r;
    PoseM(t, j, x, y, z, r);
    array<double>@ rel = MatMul(MatT(RefRot(t)), r);
    if (rel[8] < 0.9999)
        return false;               // tilted against it
    double d = Math::atan2(rel[1], rel[0]) * 180 / PI;
    d -= 90 * Math::floor(d / 90 + 0.5);
    return Math::abs(d) < 0.5;
}

// Floor k's middle and base in the frame positions are given in (see gRef).
void FloorAt(const Tower@ t, int k, double &out x, double &out y, double &out z)
{
    double px, py, pz;
    array<double>@ r;
    PoseM(t, k, px, py, pz, r);
    MatApply(MatT(RefRot(t)), px - t.ox, py - t.oy, pz - t.oz, x, y, z);
    x += t.ox;
    y += t.oy;
    z += t.oz;
}

// Sets floor k's offset and turn so that it stands at (x, y, z) turned yaw on the map, the floors before it as they are.
void SetPose(Tower@ t, int k, double x, double y, double z, const array<double>@ rot)
{
    double px = t.ox, py = t.oy, pz = t.oz;
    array<double>@ pr = RotMatrix(0, t.yaw, 0);
    if (k >= 1)
        PoseM(t, k - 1, px, py, pz, pr);
    double dx = 0, dy = 0, dz = 0;
    if (k >= 1)
        Offset(t, t.floors[k].direction, dx, dy, dz);
    array<double>@ back = MatT(pr);
    double lx, ly, lz;
    MatApply(back, x - px, y - py, z - pz, lx, ly, lz);
    t.floors[k].mx = Math::floor((lx - dx) * 100 + 0.5) / 100;
    t.floors[k].my = Math::floor((ly - dy) * 100 + 0.5) / 100;
    t.floors[k].mz = Math::floor((lz - dz) * 100 + 0.5) / 100;
    double p, yw, rl;
    ToRotator(MatMul(back, rot), p, yw, rl);
    t.floors[k].pitch = p;
    t.floors[k].turn = yw;
    t.floors[k].roll = rl;
}

// The offset a floor joined in `direction` sits at from the one before it.
void Offset(const Tower@ t, int direction, double &out dx, double &out dy, double &out dz)
{
    dx = dy = dz = 0;
    if (direction == UP)
        dz = t.height;
    else if (direction == DOWN)
        dz = -t.height;
    else
    {
        int side = direction - 1;
        dx = side == 0 ? Step(t) : (side == 2 ? -Step(t) : 0);
        dy = side == 1 ? Step(t) : (side == 3 ? -Step(t) : 0);
    }
}

// Whether floor k (moved by dz with the floors after it) would stay above floor 1's bottom, out of the water.
bool AboveWater(const Tower@ t, int k, double dz)
{
    for (int i = k; i < int(t.floors.length()); i++)
    {
        double x, y, z;
        FloorAt(t, i, x, y, z);
        if (z + dz < t.oz - 1)
            return false;
    }
    return true;
}

// Which of floor k's sides are open: where the floor before or after it joins sideways.
// Rooms: whether floor j's room is right next to floor k's: on side 0..3, above (4) or below (5).
const int ABOVE = 4, BELOW = 5;
bool RoomNext(const Tower@ t, int k, int j, int where)
{
    if (j < 0 || j >= int(t.floors.length()) || k < 0 || k >= int(t.floors.length()))
        return false;
    if (!Aligned(t, j) || !Aligned(t, k))
        return false;
    double kx, ky, kz, jx, jy, jz;
    FloorAt(t, k, kx, ky, kz);
    FloorAt(t, j, jx, jy, jz);
    double step = Step(t), h = t.height;
    double wx = kx + (where == 0 ? step : (where == 2 ? -step : 0)), wy = ky + (where == 1 ? step : (where == 3 ? -step : 0));
    double wz = kz + (where == ABOVE ? h : (where == BELOW ? -h : 0));
    return Near(jx, wx, 1) && Near(jy, wy, 1) && Near(jz, wz, 1);
}

bool SideOpen(const Tower@ t, int k, int side)
{
    // rooms: open where the floor before or after it is right beside it, wherever they stand (moved by hand too)
    if (Rooms(t))
        return RoomNext(t, k, k - 1, side) || RoomNext(t, k, k + 1, side);
    if (k >= 1 && Sideways(t.floors[k].direction) && (t.floors[k].direction - 1 + 2) % 4 == side)
        return true;        // the floor before is on this side
    if (k + 1 < int(t.floors.length()) && Sideways(t.floors[k + 1].direction) && t.floors[k + 1].direction - 1 == side)
        return true;        // the floor after is on this side
    return false;
}

// A ceiling closes the top of a floor in a sideways run: one joined sideways, or one the next floor leaves sideways,
// unless the next floor stands right on top of it (the way up stays open). The top of a tower going straight up stays
// open.
bool HasCeiling(const Tower@ t, int k)
{
    if (Rooms(t))
    {
        // open into the floor before or after when that one is right above; closed in a sideways run
        if (RoomNext(t, k, k + 1, ABOVE) || RoomNext(t, k, k - 1, ABOVE))
            return false;
        for (int s = 0; s < 4; s++)
            if (RoomNext(t, k, k - 1, s) || RoomNext(t, k, k + 1, s))
                return true;
        return false;
    }
    bool nextExists = k + 1 < int(t.floors.length());
    if (nextExists && t.floors[k + 1].direction == UP)
        return false;
    if (k >= 1 && t.floors[k].direction == DOWN)
        return false;       // its top opens into the floor above, where the ball came from
    bool joinedSideways = k >= 1 && Sideways(t.floors[k].direction);
    bool leftSideways = nextExists && Sideways(t.floors[k + 1].direction);
    return joinedSideways || leftSideways;
}

string Problem(const Tower &in t)
{
    if (t.floors.length() < 1 || t.floors.length() > 300)
        return "floors: 1 to 300";
    if (t.width < 600)
        return "width: at least 600";
    if (t.height < 200)
        return "floor height: at least 200";
    if (t.wall < 10)
        return "wall: at least 10";
    return "";
}

// --- frame parts -----------------------------------------------------------------------------------------------------

class Part
{
    double x, y, z, pitch, yaw, sx, sy, sz;
    double roll = 0;
    int kind;
    int material = -1;
    int floor = -1;
    bool plane = false;     // a glass plane (AsGlassPlane), not a cube
}

// A glass part as the flat glass plane: the same box, the plane's thin side along the part's thinnest, its pivot at the
// bottom centre of the plane as turned.
void AsGlassPlane(Part@ p)
{
    double lx = p.sx * CUBE_SIZE, ly = p.sy * CUBE_SIZE, lz = p.sz * CUBE_SIZE;
    array<double>@ turn = RotMatrix(p.pitch, p.yaw, p.roll);
    double cx, cy, cz;
    MatApply(turn, 0, 0, lz / 2, cx, cy, cz);           // the box's middle
    cx += p.x;
    cy += p.y;
    cz += p.z;
    array<double>@ q;
    double thick, wide, tall;
    if (lx <= ly && lx <= lz)
    {
        @q = RotMatrix(0, 0, 0);
        thick = lx;
        wide = ly;
        tall = lz;
    }
    else if (ly <= lz)
    {
        @q = RotMatrix(0, 90, 0);                       // its thin side along the part's Y
        thick = ly;
        wide = lx;
        tall = lz;
    }
    else
    {
        @q = RotMatrix(90, 0, 0);                       // along the part's Z (a glass bottom)
        thick = lz;
        wide = ly;
        tall = lx;
    }
    array<double>@ r = MatMul(turn, q);
    double ox, oy, oz;
    MatApply(r, 0, 0, tall / 2, ox, oy, oz);
    p.x = cx - ox;
    p.y = cy - oy;
    p.z = cz - oz;
    ToRotator(r, p.pitch, p.yaw, p.roll);
    p.sx = thick / GLASS_THICK;
    p.sy = wide / GLASS_WIDE;
    p.sz = tall / GLASS_TALL;
    p.plane = true;
}

double NormalYaw(double yaw)
{
    while (yaw > 180)
        yaw -= 360;
    while (yaw <= -180)
        yaw += 360;
    return yaw;
}

// A box in side w's frame of a floor whose middle is (fx, fy) (sizes along that frame's axes), its bottom at z.
void AddSideBox(array<Part@>@ parts, int kind, int floor, int material, double fx, double fy, int w,
                double cx, double cy, double z, double sx, double sy, double sz)
{
    int q = ((w % 4) + 4) % 4;
    double c = q == 0 ? 1 : (q == 2 ? -1 : 0);
    double s = q == 1 ? 1 : (q == 3 ? -1 : 0);
    Part@ p = Part();
    p.x = fx + cx * c - cy * s;
    p.y = fy + cx * s + cy * c;
    p.z = z;
    p.pitch = 0;
    p.yaw = NormalYaw(q * 90);
    p.sx = sx / CUBE_SIZE;
    p.sy = sy / CUBE_SIZE;
    p.sz = sz / CUBE_SIZE;
    p.kind = kind;
    p.material = material;
    p.floor = floor;
    parts.insertLast(p);
}

// Floor k's frame: its bottom (if solid), and walls (a pinwheel; where a side is open its corner post stays), or
// corner pillars and rims, in its colour (a glass side in glass).
bool legacyFrames = false;          // build frames the way 0.8 to 0.9.0 did (only to recognise them)
bool legacyStrips = false;          // bottoms over the strip below another floor's wall, as up to 0.13.0 (the same)

// The glass is always one pane the floor's full width and height (the panes of floors side by side or stacked meet),
// and the rest is built around it: bottoms and ceilings stop at it, and where a wall would have run on past it into a
// corner, that corner is a post of its own in the floor's colour.
// Older ways, only to recognise them: 1 as 0.13.4 to 0.15.1 (the glass stopping below a ceiling, which covered it, and
// taking a corner), 2 as up to 0.13.3 (full height, taking a corner).
int legacyGlass = 0;

bool GlassUnderCeiling(const Tower@ t, int k)
{
    const Floor@ f = t.floors[k];
    int g = f.glass;
    // (whatever its neighbours: in a sideways run the sides beside the glass are open, and its glass runs on into the
    // next floor's, under that floor's ceiling)
    // (not under another floor's bottom: there the glass runs on up to that floor's, the two panes meeting; up to 0.15.0
    // it stopped below the ceiling there too)
    return legacyGlass == 1 && f.style == SHAFT && g >= 0 && !SideOpen(t, k, g) && HasCeiling(t, k) &&
           (legacyShared == 1 || !CeilingUnderBottom(t, k));
}

double Lo(double a, double b) { return a < b ? a : b; }
double Hi(double a, double b) { return a > b ? a : b; }

// The strip of floor k's bottom beyond its wall line on side s (from z0 to z1), against every other floor's walls,
// pillars and rims.
// A piece of floor k's bottom (a box in side s's frame), unless another floor's wall, pillar or rim is in its place.
void AddUnlessUnderWall(array<Part@>@ parts, const Tower@ t, int k, int colour, double fx, double fy, int s, double cx,
                        double cy, double z, double sx, double sy, double thick = SLAB)
{
    array<Part@> one;
    AddSideBox(one, GROUND_KIND, k, colour, fx, fy, s, cx, cy, z, sx, sy, thick);
    Part@ p = one[0];
    if (!legacyStrips && OverlapsOtherWalls(t, k, p))
        return;
    parts.insertLast(p);
}

// A piece of floor k's ceiling, unless any wall, pillar or rim (this floor's too) is in its place.
void AddCeilingPiece(array<Part@>@ parts, const Tower@ t, int k, int colour, double fx, double fy, int s, double cx,
                     double cy, double z, double sx, double sy, double thick = SLAB)
{
    array<Part@> one;
    AddSideBox(one, GROUND_KIND, k, colour, fx, fy, s, cx, cy, z, sx, sy, thick);
    Part@ p = one[0];
    if (OverlapsOtherWalls(t, k, p) || OverlapsWallsOf(t, k, p))
        return;
    parts.insertLast(p);
}

bool OverlapsWallsOf(const Tower@ t, int j, const Part@ piece)
{
    double x0, x1, y0, y1, z0, z1;
    Extent(piece, x0, x1, y0, y1, z0, z1);
    array<Part@>@ walls = Walls(t, j);
    for (uint i = 0; i < walls.length(); i++)
    {
        double a0, a1, b0, b1, c0, c1;
        Extent(walls[i], a0, a1, b0, b1, c0, c1);
        if (Lo(x1, a1) - Hi(x0, a0) > 0.5 && Lo(y1, b1) - Hi(y0, b0) > 0.5 && Lo(z1, c1) - Hi(z0, c0) > 0.5)
            return true;
    }
    return false;
}

void Extent(const Part@ p, double &out x0, double &out x1, double &out y0, double &out y1, double &out z0, double &out z1)
{
    bool quarter = Math::abs(Math::abs(NormalYaw(p.yaw)) - 90) < 1;
    double ex = (quarter ? p.sy : p.sx) * CUBE_SIZE / 2, ey = (quarter ? p.sx : p.sy) * CUBE_SIZE / 2;
    x0 = p.x - ex;
    x1 = p.x + ex;
    y0 = p.y - ey;
    y1 = p.y + ey;
    z0 = p.z;
    z1 = p.z + p.sz * CUBE_SIZE;
}

bool OverlapsOtherWalls(const Tower@ t, int k, const Part@ piece)
{
    double x0, x1, y0, y1, z0, z1;
    Extent(piece, x0, x1, y0, y1, z0, z1);
    for (int j = 0; j < int(t.floors.length()); j++)
    {
        if (j == k)
            continue;
        array<Part@>@ walls = Walls(t, j);
        for (uint i = 0; i < walls.length(); i++)
        {
            double a0, a1, b0, b1, c0, c1;
            Extent(walls[i], a0, a1, b0, b1, c0, c1);
            if (Lo(x1, a1) - Hi(x0, a0) > 0.5 && Lo(y1, b1) - Hi(y0, b0) > 0.5 && Lo(z1, c1) - Hi(z0, c0) > 0.5)
                return true;
        }
    }
    return false;
}

bool legacySingleSlab = false;      // a bottom in one slab, as up to 0.13.5 (only to recognise it)
bool legacyJoint = false;           // the strip between sideways floors the later floor's, as up to 0.13.6 (the same)

// A floor stacked right on top of one with a ceiling (a sideways run above another): its bottom and that ceiling
// would be the same slab, so they share it, each half as thick in its own colour (the ceiling the lower half).
// (Only to recognise older frames: 1 as 0.15.0 built them, the glass below stopping under the ceiling; 2 as up to
// 0.14.1, both slabs full.)
int legacyShared = 0;

bool BottomOnCeiling(const Tower@ t, int k)
{
    if (legacyShared == 2 || !t.floors[k].bottom)
        return false;
    double x, y, z;
    FloorAt(t, k, x, y, z);
    for (int j = 0; j < int(t.floors.length()); j++)
    {
        if (j == k || !HasCeiling(t, j))
            continue;
        double jx, jy, jz;
        FloorAt(t, j, jx, jy, jz);
        if (Near(jx, x, 1) && Near(jy, y, 1) && Near(jz + t.height, z, 1))
            return true;
    }
    return false;
}

bool CeilingUnderBottom(const Tower@ t, int k)
{
    if (legacyShared == 2 || !HasCeiling(t, k))
        return false;
    double x, y, z;
    FloorAt(t, k, x, y, z);
    for (int j = 0; j < int(t.floors.length()); j++)
    {
        if (j == k || !t.floors[j].bottom)
            continue;
        double jx, jy, jz;
        FloorAt(t, j, jx, jy, jz);
        if (Near(jx, x, 1) && Near(jy, y, 1) && Near(z + t.height, jz, 1))
            return true;
    }
    return false;
}

bool AnySharedSlab(const Tower@ t)
{
    for (int k = 0; k < int(t.floors.length()); k++)
        if (BottomOnCeiling(t, k))
            return true;
    return false;
}

// The ways frames were built, to recognise them all: 48 (144 where slabs are shared). Pass 0 is today's.
const int LEGACY_PASSES = 48;

void SetLegacy(int pass)
{
    legacyFrames = (pass & 1) != 0;
    legacyStrips = (pass & 2) != 0;
    legacySingleSlab = (pass & 4) != 0;
    legacyJoint = (pass & 8) != 0;
    legacyGlass = (pass >> 4) % 3;
    legacyShared = pass / 48;
    @wallCacheFor = null;           // walls differ from one way to another
}

// Every floor's walls (worked out once while a tower's frames are, instead of again for every piece of every floor).
const Tower@ wallCacheFor = null;
array<array<Part@>@> wallCache;

void CacheWalls(const Tower@ t)
{
    @wallCacheFor = null;
    wallCache.resize(0);
    for (int j = 0; j < int(t.floors.length()); j++)
        wallCache.insertLast(FloorFrame(t, j, false));
    @wallCacheFor = t;
}

array<Part@>@ Walls(const Tower@ t, int j)
{
    if (wallCacheFor !is null && t is wallCacheFor && j < int(wallCache.length()))
        return wallCache[j];
    return FloorFrame(t, j, false);
}

bool StripUnderWall(const Tower@ t, int k, int s, double fx, double fy, double z0, double z1)
{
    double half = Half(t), a = Outer(t);
    double x0 = fx - a, x1 = fx + a, y0 = fy - a, y1 = fy + a;
    if (s == 0)
        x0 = fx + half;
    else if (s == 1)
        y0 = fy + half;
    else if (s == 2)
        x1 = fx - half;
    else
        y1 = fy - half;
    for (int j = 0; j < int(t.floors.length()); j++)
    {
        if (j == k)
            continue;
        array<Part@>@ walls = Walls(t, j);
        for (uint i = 0; i < walls.length(); i++)
        {
            Part@ p = walls[i];
            bool quarter = Math::abs(Math::abs(NormalYaw(p.yaw)) - 90) < 1;
            double ex = (quarter ? p.sy : p.sx) * CUBE_SIZE / 2, ey = (quarter ? p.sx : p.sy) * CUBE_SIZE / 2;
            double pz1 = p.z + p.sz * CUBE_SIZE;
            if (Lo(x1, p.x + ex) - Hi(x0, p.x - ex) > 0.5 && Lo(y1, p.y + ey) - Hi(y0, p.y - ey) > 0.5 &&
                Lo(z1, pz1) - Hi(z0, p.z) > 0.5)
                return true;
        }
    }
    return false;
}

// The piece at the end of floor k's glass towards side e: glass when side e is open to a floor with its glass on the
// same side (the two panes meet there), else the floor's colour.
int JoinMaterial(const Tower@ t, int k, int e, int prevSide, int nextSide)
{
    int n = e == prevSide ? k - 1 : (e == nextSide ? k + 1 : -1);
    if (n < 0 || n >= int(t.floors.length()))
        return t.floors[k].colour;
    const Floor@ o = t.floors[n];
    return o.style == SHAFT && o.glass == t.floors[k].glass ? GLASS_MATERIAL : t.floors[k].colour;
}

// Every floor's place, worked out once per shape of the tower.
string placesFor = "";
array<double> placeX, placeY, placeZ;

// The floor whose room is at (x, y, z) (its middle and base), or -1.
int RoomAt(const Tower@ t, double x, double y, double z)
{
    string shape = PackTower(t) + "#" + gRef;       // positions are in gRef's frame
    if (shape != placesFor)
    {
        placesFor = shape;
        placeX.resize(0);
        placeY.resize(0);
        placeZ.resize(0);
        for (int j = 0; j < int(t.floors.length()); j++)
        {
            double px, py, pz;
            FloorAt(t, j, px, py, pz);
            if (!Aligned(t, j))
                pz = -1e12;         // turned another way: never right next to anything
            placeX.insertLast(px);
            placeY.insertLast(py);
            placeZ.insertLast(pz);
        }
    }
    for (uint j = 0; j < placeX.length(); j++)
        if (Near(placeX[j], x, 1) && Near(placeY[j], y, 1) && Near(placeZ[j], z, 1))
            return int(j);
    return -1;
}

// Whether a room beside floor k's on side s, dz above or below it, has its wall (or rims) on the side facing the
// spot right above or below floor k's room (that spot empty): that wall's edge is where k's outer bottom (or ceiling)
// has its edge.
bool WallAtSlabEdge(const Tower@ t, int k, int s, double dz)
{
    double fx, fy, z;
    FloorAt(t, k, fx, fy, z);
    double step = Step(t);
    int r = RoomAt(t, fx + (s == 0 ? step : (s == 2 ? -step : 0)), fy + (s == 1 ? step : (s == 3 ? -step : 0)), z + dz);
    if (r < 0 || t.floors[r].style == NO_FRAME || SideOpen(t, r, (s + 2) % 4))
        return false;
    return RoomAt(t, fx, fy, z + dz) < 0;
}

// Floor k's bottom or ceiling outside its room (at base z0). Along a side where another room's wall meets its edge
// (that room beside and below, or beside and above), the corner square they would both fill is split: the wall
// reaches half way into it, and the slab's edge there is a strip half as thick, on the other half.
void AddOuterSlab(array<Part@>@ parts, const Tower@ t, int k, double fx, double fy, double z0, double dz, bool ceiling)
{
    const Floor@ f = t.floors[k];
    double half = Half(t), w = t.wall;
    array<bool> edge = {false, false, false, false};
    array<double> r = {half, half, half, half};
    for (int s = 0; s < 4; s++)
        if (WallAtSlabEdge(t, k, s, dz))
        {
            edge[s] = true;
            r[s] = half - w;
        }
    AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, (r[0] - r[2]) / 2, (r[1] - r[3]) / 2, z0, r[0] + r[2], r[1] + r[3],
               SLAB);
    for (int s = 0; s < 4; s++)
    {
        if (!edge[s])
            continue;
        // each edge strip runs on into the corner after it (a pinwheel: two strips never share a corner); the wall
        // comes from above a ceiling and from below a bottom, so the strip is the half away from it
        double y0 = -r[(s + 3) % 4], y1 = half;
        AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, s, half - w / 2, (y0 + y1) / 2, ceiling ? z0 : z0 + SLAB / 2, w,
                   y1 - y0, SLAB / 2);
    }
}

// Floor k's frame in the rooms layout. Its room is width x width x height; everything is outside it, each piece just
// the size of the room's face (no corner pieces): a wall (or the glass) on each closed side, a bottom below it if it
// has one, a ceiling above it if it has one. Where the next room is another floor's that it doesn't join (a run
// that came round beside or on top of an earlier one), the two share that face: each puts half the thickness on its
// own side of it, in its own colour.
array<Part@>@ RoomFrame(const Tower@ t, int k, bool withSlabs)
{
    array<Part@> parts;
    const Floor@ f = t.floors[k];
    double fx, fy, z;
    FloorAt(t, k, fx, fy, z);
    double h = t.height, w = t.wall, half = Half(t), step = Step(t);
    // a half slab is inside the room: it stops at the half walls (shared faces) inside it too
    array<double> reach = {half, half, half, half};
    for (int i = 0; i < 4; i++)
    {
        double nx = fx + (i == 0 ? step : (i == 2 ? -step : 0)), ny = fy + (i == 1 ? step : (i == 3 ? -step : 0));
        if (f.style == SHAFT && !SideOpen(t, k, i) && RoomAt(t, nx, ny, z) >= 0)
            reach[i] = half - w / 2;
    }
    double hx = (reach[0] - reach[2]) / 2, hy = (reach[1] - reach[3]) / 2, hw = reach[0] + reach[2], hd = reach[1] + reach[3];
    if (withSlabs && f.bottom && !RoomNext(t, k, k - 1, BELOW) && !RoomNext(t, k, k + 1, BELOW))
    {
        if (RoomAt(t, fx, fy, z - h) >= 0)
            AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, hx, hy, z, hw, hd, SLAB / 2);
        else
            AddOuterSlab(parts, t, k, fx, fy, z - SLAB, -h, false);
    }
    if (withSlabs && HasCeiling(t, k))
    {
        if (RoomAt(t, fx, fy, z + h) >= 0)
            AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, hx, hy, z + h - SLAB / 2, hw, hd, SLAB / 2);
        else
            AddOuterSlab(parts, t, k, fx, fy, z + h, h, true);
    }
    for (int i = 0; i < 4; i++)
    {
        if (SideOpen(t, k, i))
            continue;
        double nx = fx + (i == 0 ? step : (i == 2 ? -step : 0)), ny = fy + (i == 1 ? step : (i == 3 ? -step : 0));
        bool shared = RoomAt(t, nx, ny, z) >= 0;
        // outside a room the wall stands where the room beside would be; a room above that spot has its bottom over
        // the wall's top edge, one below it its ceiling under the bottom edge: the wall stops at those
        double z0 = z, z1 = z + h;
        if (!shared)
        {
            int above = RoomAt(t, nx, ny, z + h), below = RoomAt(t, nx, ny, z - h);
            // (the corner where they meet is split: the wall reaches half way through the slab's edge, the slab's
            // edge has the other half; see AddOuterSlab)
            if (above >= 0 && t.floors[above].bottom)
                z1 -= SLAB / 2;
            if (below >= 0 && HasCeiling(t, below))
                z0 += SLAB / 2;
        }
        if (f.style == SHAFT)
        {
            int material = i == f.glass ? GLASS_MATERIAL : f.colour;
            if (shared)
                AddSideBox(parts, WALL, k, material, fx, fy, i, half - w / 4, 0, z, w / 2, t.width, h);
            else
                AddSideBox(parts, WALL, k, material, fx, fy, i, half + w / 2, 0, z0, w, t.width, z1 - z0);
        }
        else if (f.style == OPEN)
        {
            // rims along the bottom and top of the side, and a pillar at the corner after it when both sides there
            // are closed (an open frame is its edges)
            // (none along a face shared with another room: they would be inside the rooms)
            if (!shared)
            {
                AddSideBox(parts, RIM_KIND, k, f.colour, fx, fy, i, half + w / 2, 0, z0, w, t.width, w);
                AddSideBox(parts, RIM_KIND, k, f.colour, fx, fy, i, half + w / 2, 0, z1 - w, w, t.width, w);
            }
            if (!SideOpen(t, k, (i + 1) % 4))
                AddSideBox(parts, WALL, k, f.colour, fx, fy, i, half + w / 2, half + w / 2, z, w, w, h);
        }
    }
    return parts;
}

bool glassPlanes = true;        // MapFrame gives glass as glass planes (false: as the M_Glass cubes up to 0.33.0)
array<Part@>@ MapFrame(const Tower@ t, int k)
{
    int saved = gRef;
    gRef = k;
    array<Part@>@ parts = FloorFrame(t, k);
    array<double>@ r = RefRot(t);
    gRef = saved;
    bool plain = r[2] == 0 && r[5] == 0 && r[0] == 1;
    for (uint i = 0; i < parts.length() && !plain; i++)
    {
        Part@ p = parts[i];
        double wx, wy, wz;
        MatApply(r, p.x - t.ox, p.y - t.oy, p.z - t.oz, wx, wy, wz);
        p.x = t.ox + wx;
        p.y = t.oy + wy;
        p.z = t.oz + wz;
        ToRotator(MatMul(r, RotMatrix(p.pitch, p.yaw, p.roll)), p.pitch, p.yaw, p.roll);
    }
    for (uint i = 0; i < parts.length() && glassPlanes; i++)
        if (parts[i].material == GLASS_MATERIAL)
            AsGlassPlane(parts[i]);
    return parts;
}

array<Part@>@ FloorFrame(const Tower@ t, int k, bool withSlabs = true)
{
    if (Rooms(t))
        return RoomFrame(t, k, withSlabs);
    array<Part@> parts;
    const Floor@ f = t.floors[k];
    double fx, fy, z;
    FloorAt(t, k, fx, fy, z);
    double h = t.height, w = t.wall, half = Half(t), a = Outer(t);
    if (f.bottom && withSlabs && !legacySingleSlab)
    {
        // In pieces: the inside, a strip under each side's wall and a square under each corner. A strip or corner is
        // left out towards a next floor joined sideways with a bottom of its own (that one covers the strip between
        // them), and where another floor's wall is already there (one whose top is just at this floor, below a
        // sideways joint: the two tops in the same place would flicker).
        // The strip between two floors joined sideways is the earlier floor's (when it has a bottom), so a later floor
        // never reaches over the one before it. (Up to 0.13.6 it was the later floor's.)
        int skipSide;
        if (legacyJoint)
            skipSide = k + 1 < int(t.floors.length()) && Sideways(t.floors[k + 1].direction) && t.floors[k + 1].bottom ?
                       t.floors[k + 1].direction - 1 : -1;
        else
            skipSide = k >= 1 && Sideways(f.direction) && t.floors[k - 1].bottom ? (f.direction - 1 + 2) % 4 : -1;
        // on another floor's ceiling: the upper half of the slab (the ceiling is the lower half)
        double thick = BottomOnCeiling(t, k) ? SLAB / 2 : SLAB;
        AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, 0, 0, z - thick, t.width, t.width, thick);
        for (int s = 0; s < 4; s++)
        {
            int s2 = (s + 1) % 4;
            if (s != skipSide)
                AddUnlessUnderWall(parts, t, k, f.colour, fx, fy, s, half + w / 2, 0, z - thick, w, t.width, thick);
            if (s != skipSide && s2 != skipSide)
                AddUnlessUnderWall(parts, t, k, f.colour, fx, fy, s, half + w / 2, half + w / 2, z - thick, w, w, thick);
        }
    }
    else if (f.bottom && withSlabs)
    {
        // as up to 0.13.5 (only to recognise it): one slab out to the walls' outsides, except towards a next floor
        // joined sideways with a bottom of its own, and (from 0.13.1) a side whose strip met another floor's wall
        array<double> reach = {a, a, a, a};         // +x, +y, -x, -y
        if (k + 1 < int(t.floors.length()) && Sideways(t.floors[k + 1].direction) && t.floors[k + 1].bottom)
            reach[t.floors[k + 1].direction - 1] = half;
        // and not over another floor's wall: one whose top is just at this floor (the floor below a sideways joint) fills
        // that strip itself, and the two tops in the same place would flicker
        if (withSlabs && !legacyStrips)
            for (int s = 0; s < 4; s++)
                if (reach[s] > half && StripUnderWall(t, k, s, fx, fy, z - SLAB, z))
                    reach[s] = half;
        AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, (reach[0] - reach[2]) / 2, (reach[1] - reach[3]) / 2, z - SLAB,
                   reach[0] + reach[2], reach[1] + reach[3], SLAB);
    }
    if (withSlabs && HasCeiling(t, k))
    {
        // inside the top of the floor, between its walls (or rims); across the strip to the floor before when joined
        // sideways, and to the next floor when that one has no ceiling to cover the strip
        array<double> reach = {half, half, half, half};
        if (legacyJoint)
        {
            // as up to 0.13.6: the later floor's ceiling over the strip
            if (k >= 1 && Sideways(t.floors[k].direction))
                reach[(t.floors[k].direction - 1 + 2) % 4] = a;
            if (k + 1 < int(t.floors.length()) && Sideways(t.floors[k + 1].direction) && !HasCeiling(t, k + 1))
                reach[t.floors[k + 1].direction - 1] = a;
        }
        else
        {
            // the strip is the earlier floor's: over it to the next floor; to the floor before only if that one has
            // no ceiling to cover it
            if (k + 1 < int(t.floors.length()) && Sideways(t.floors[k + 1].direction))
                reach[t.floors[k + 1].direction - 1] = a;
            if (k >= 1 && Sideways(t.floors[k].direction) && !HasCeiling(t, k - 1))
                reach[(t.floors[k].direction - 1 + 2) % 4] = a;
        }
        if (GlassUnderCeiling(t, k))
            reach[f.glass] = a;             // over the glass's top too (see the walls)
        if (legacySingleSlab)
            AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, (reach[0] - reach[2]) / 2, (reach[1] - reach[3]) / 2,
                       z + h - SLAB, reach[0] + reach[2], reach[1] + reach[3], SLAB);
        else
        {
            // in pieces (the inside, a strip on each side it reaches over, the corners between two of those), each
            // left out where a wall (this floor's or another's) already is: no two tops in the same place
            // under another floor's bottom: the lower half of the slab
            double thick = CeilingUnderBottom(t, k) ? SLAB / 2 : SLAB;
            AddSideBox(parts, GROUND_KIND, k, f.colour, fx, fy, 0, 0, 0, z + h - SLAB, t.width, t.width, thick);
            for (int s = 0; s < 4; s++)
            {
                int s2 = (s + 1) % 4;
                if (reach[s] > half)
                    AddCeilingPiece(parts, t, k, f.colour, fx, fy, s, half + w / 2, 0, z + h - SLAB, w, t.width, thick);
                if (reach[s] > half && reach[s2] > half)
                    AddCeilingPiece(parts, t, k, f.colour, fx, fy, s, half + w / 2, half + w / 2, z + h - SLAB, w, w, thick);
            }
        }
    }
    if (f.style == SHAFT)
    {
        // A pinwheel: wall i runs from the inside of the corner before it to the outside of the corner after it, so
        // each wall has one corner. The glass sits between its two neighbours instead (it has no corner), and the wall
        // after it takes that corner, running across both. An open side has no wall; its corners are filled by the
        // walls either side and the neighbour's frame.
        int g = f.glass;
        bool glassFits = !legacyFrames && g >= 0 && !SideOpen(t, k, g) && !SideOpen(t, k, (g + 1) % 4);
        // the strip between floors joined sideways is the earlier floor's: walls of this floor that would run into the
        // strip towards the floor before stop at its wall line, and walls that start at the strip towards the next floor
        // run across it
        int prevSide = k >= 1 && Sideways(f.direction) ? (f.direction - 1 + 2) % 4 : -1;
        int nextSide = k + 1 < int(t.floors.length()) && Sideways(t.floors[k + 1].direction) ? t.floors[k + 1].direction - 1 : -1;
        for (int i = 0; i < 4; i++)
        {
            if (SideOpen(t, k, i))
                continue;
            double y0 = -half, y1 = a;
            if (!legacyJoint && (i + 1) % 4 == prevSide)
                y1 = half;
            if (!legacyJoint && (i + 3) % 4 == nextSide)
                y0 = -a;
            if (glassFits && i == g)
                y1 = half;                  // the glass: between the walls
            if (glassFits && i == (g + 1) % 4)
                y0 = -a;                    // the wall after it: across the glass's corner too
            // under a ceiling the glass stops below it (the ceiling reaches over it), or its top would be a see-through
            // strip beside the ceiling
            double height = i == g && GlassUnderCeiling(t, k) ? h - SLAB : h;
            if (i == g && legacyGlass == 0)
            {
                // the pane exactly the floor's width; what the wall would have run on past it is a post, or glass too
                // where it joins the glass of the floor beside on the same side (the panes connected)
                if (y0 < -half - 0.5)
                    AddSideBox(parts, WALL, k, JoinMaterial(t, k, (i + 3) % 4, prevSide, nextSide), fx, fy, i, half + w / 2,
                               (y0 - half) / 2, z, w, -half - y0, h);
                if (y1 > half + 0.5)
                    AddSideBox(parts, WALL, k, JoinMaterial(t, k, (i + 1) % 4, prevSide, nextSide), fx, fy, i, half + w / 2,
                               (half + y1) / 2, z, w, y1 - half, h);
                y0 = Hi(y0, -half);
                y1 = Lo(y1, half);
            }
            AddSideBox(parts, WALL, k, i == g ? GLASS_MATERIAL : f.colour, fx, fy, i, half + w / 2, (y0 + y1) / 2, z, w,
                       y1 - y0, height);
        }
    }
    else if (f.style == OPEN)
    {
        // Corner pillars the full height, and rims as thick as the pillars along the bottom and the top of each closed
        // side, between the pillars.
        for (int i = 0; i < 4; i++)
        {
            // the pillar between side i and the next one; at an open side the neighbour's frame has that corner
            if (!SideOpen(t, k, i) && !SideOpen(t, k, (i + 1) % 4))
                AddSideBox(parts, WALL, k, f.colour, fx, fy, i, half + w / 2, half + w / 2, z, w, w, h);
            if (SideOpen(t, k, i))
                continue;
            AddSideBox(parts, RIM_KIND, k, f.colour, fx, fy, i, half + w / 2, 0, z, w, t.width, w);
            AddSideBox(parts, RIM_KIND, k, f.colour, fx, fy, i, half + w / 2, 0, z + h - w, w, t.width, w);
        }
    }
    return parts;
}

// --- pieces in the current tower --------------------------------------------------------------------------------------

bool Near(double a, double b, double tolerance) { return Math::abs(a - b) <= tolerance; }

// Which floor of the tower a point is in: inside a floor's box (its bottom slab counts as its own), or -1.
int FloorOfPoint(const Tower@ t, double mapX, double mapY, double z)
{
    double r = Outer(t) + MARGIN;
    int slabFloor = -1, nearFloor = -1;
    for (int k = 0; k < int(t.floors.length()); k++)
    {
        double fx, fy, fz;
        array<double>@ rot;
        PoseM(t, k, fx, fy, fz, rot);
        // the point from the floor's middle and base, along its own axes
        double dx, dy, dz;
        MatApply(MatT(rot), mapX - fx, mapY - fy, z - fz, dx, dy, dz);
        if (Math::abs(dx) > r || Math::abs(dy) > r)
            continue;
        // inside the room itself first (rooms touch: a point just inside one is also near the next)
        bool inside = Math::abs(dx) <= Half(t) && Math::abs(dy) <= Half(t);
        if (dz >= -1 && dz < t.height - 1)
        {
            if (inside)
                return k;
            if (nearFloor < 0)
                nearFloor = k;
        }
        if (slabFloor < 0 && t.floors[k].bottom && dz >= -SLAB - 1 && dz < -1)
            slabFloor = k;
    }
    return nearFloor >= 0 ? nearFloor : slabFloor;
}

string frameCacheShape = "";
array<Part@> frameCache;

// Every floor's frame as built now and as every older version built it.
array<Part@>@ AllFrameShapes(const Tower@ t)
{
    array<Part@> frame;
    // older shared slabs only where slabs are shared; rooms have only ever been built one way
    int passes = Rooms(t) ? 1 : (AnySharedSlab(t) ? LEGACY_PASSES * 3 : LEGACY_PASSES);
    for (int pass = 0; pass < passes; pass++)
    {
        SetLegacy(pass);
        CacheWalls(t);
        for (int k = 0; k < int(t.floors.length()); k++)
        {
            array<Part@>@ fp = MapFrame(t, k);
            for (uint i = 0; i < fp.length(); i++)
                frame.insertLast(fp[i]);
        }
    }
    SetLegacy(0);
    // and its glass as up to 0.33.0 built it (cubes in M_Glass)
    glassPlanes = false;
    CacheWalls(t);
    for (int k = 0; k < int(t.floors.length()); k++)
    {
        array<Part@>@ fp = MapFrame(t, k);
        for (uint i = 0; i < fp.length(); i++)
            if (fp[i].material == GLASS_MATERIAL)
                frame.insertLast(fp[i]);
    }
    glassPlanes = true;
    return frame;
}

array<int> pieceIds;
array<int> pieceFloor;
array<int> pieceKind;           // the frame's kinds, OBSTACLE for everything else

// Reads the pieces in the current tower and tells its frame's apart: a cube where one of the frame's parts is, at its
// size (that part's floor wins over the box the piece is in, for corner posts shared by two floors).
// The tower moved by hand (its pieces dragged with the editor's gizmo): where its frame is now. Each piece the size of
// the first frame part is tried as that part, and the offset that puts the most of the frame on pieces of the same
// size wins, if it finds at least 4 in 5 of them. True when the tower was found somewhere else and follows it.
bool FollowMovedTower(Tower@ t)
{
    array<Part@> expected;          // in the tower's own frame
    for (int k = 0; k < int(t.floors.length()); k++)
    {
        array<Part@>@ parts = MapFrame(t, k);
        for (uint i = 0; i < parts.length(); i++)
        {
            FromMap(t, parts[i].x, parts[i].y, parts[i].x, parts[i].y);
            parts[i].yaw = NormalYaw(parts[i].yaw - t.yaw);
            expected.insertLast(parts[i]);
        }
    }
    if (expected.length() < 2)
        return false;
    array<int>@ pieces = Editor::Pieces();
    array<string> keys;
    array<int> candidates;
    const Part@ first = expected[0];
    for (uint i = 0; i < pieces.length(); i++)
    {
        double x, y, z, sx, sy, sz;
        if (!Editor::GetLocation(pieces[i], x, y, z) || !Editor::GetScale(pieces[i], sx, sy, sz))
            continue;
        keys.insertLast(Key(x, y, z, sx, sy, sz));
        if (Near(sx, first.sx, 0.002) && Near(sy, first.sy, 0.002) && Near(sz, first.sz, 0.002))
            candidates.insertLast(pieces[i]);
    }
    keys.sortAsc();
    // each candidate as the first part, turned as it is (or half a turn more: a box looks the same): where floor 1
    // would stand then, and how much of the frame is on pieces there
    int best = 0;
    double bestX = t.ox, bestY = t.oy, bestZ = 0, bestYaw = t.yaw;
    for (uint c = 0; c < candidates.length() && c < 2000; c++)
    {
        double x, y, z, pitch, yaw, roll;
        Editor::GetLocation(candidates[c], x, y, z);
        Editor::GetRotation(candidates[c], pitch, yaw, roll);
        double dz = Math::floor(z - first.z + 0.5);
        for (int half = 0; half < 2; half++)
        {
            double turn = NormalYaw(yaw - first.yaw + half * 180);
            turn = Math::floor(turn * 100 + 0.5) / 100;
            double r = turn * PI / 180, cs = Math::cos(r), sn = Math::sin(r);
            // floor 1's middle such that the first part lands on this piece
            double fx = first.x - t.ox, fy = first.y - t.oy;
            double ox = x - (cs * fx - sn * fy), oy = y - (sn * fx + cs * fy);
            int found = 0;
            for (uint i = 0; i < expected.length(); i++)
            {
                const Part@ p = expected[i];
                double px = p.x - t.ox, py = p.y - t.oy;
                if (SortedHas(keys, Key(ox + cs * px - sn * py, oy + sn * px + cs * py, p.z + dz, p.sx, p.sy, p.sz)))
                    found++;
                else if (int(i) - found > int(expected.length()) / 5)
                    break;              // can't reach 4 in 5 any more
            }
            if (found > best)
            {
                best = found;
                bestX = ox;
                bestY = oy;
                bestZ = dz;
                bestYaw = turn;
            }
        }
    }
    bool turned = Math::abs(NormalYaw(bestYaw - t.yaw)) > 0.01;
    if (best * 5 < int(expected.length()) * 4 ||
        (!turned && Math::abs(bestX - t.ox) + Math::abs(bestY - t.oy) + Math::abs(bestZ) < 1))
        return false;
    t.ox = bestX;
    t.oy = bestY;
    t.oz += bestZ;
    t.yaw = bestYaw;
    Save();
    Log::Info(t.name + " was moved in the editor: it now stands at " + Num(t.ox) + ", " + Num(t.oy) + ", " + Num(t.oz) +
              (t.yaw != 0 ? ", turned " + Num(t.yaw) + " degrees" : "") + " (" + best + " of " + expected.length() +
              " frame pieces found there)");
    return true;
}

bool SortedHas(const array<string>@ sorted, const string &in key)
{
    int lo = 0, hi = int(sorted.length()) - 1;
    while (lo <= hi)
    {
        int mid = (lo + hi) / 2;
        if (sorted[mid] == key)
            return true;
        if (sorted[mid] < key)
            lo = mid + 1;
        else
            hi = mid - 1;
    }
    return false;
}

bool handMoved = false;
string checkedMap = "";        // the map as last looked at for hand moves
string lastMap2 = "";          // the map last frame, and since when it has been so
double mapStillSince = 0;         // floors were found moved by hand: their neighbours' frames want rebuilding

// Floors whose frame isn't where the tower has it at all, found elsewhere: among the pieces no floor claims, the
// offset that puts the most of that floor's frame (as it was) on pieces of the same size, at least 4 in 5. Each such
// floor takes that offset, and the next one the opposite, so the floors after it stay. True when any moved.
bool FollowMovedFloors(Tower@ t)
{
    int n = int(t.floors.length());
    array<int> found(n, 0);
    array<int> claimed;
    for (uint i = 0; i < pieceIds.length(); i++)
        if (pieceKind[i] != OBSTACLE)
        {
            claimed.insertLast(pieceIds[i]);
            if (pieceFloor[i] >= 0 && pieceFloor[i] < n)
                found[pieceFloor[i]]++;
        }
    // only when some floor that has a frame found none of it where it should be
    bool missing = false;
    for (int k = 0; k < n && !missing; k++)
        missing = found[k] == 0 && FloorFrame(t, k).length() >= 2;
    if (!missing)
        return false;
    claimed.sortAsc();
    array<string> keys;
    array<double> lx, ly, lz, lsx, lsy, lsz, lpitch, lyaw, lroll;
    array<int>@ pieces = Editor::Pieces();
    for (uint i = 0; i < pieces.length(); i++)
    {
        if (claimed.find(pieces[i]) >= 0)
            continue;
        double x, y, z, sx, sy, sz;
        if (!Editor::GetLocation(pieces[i], x, y, z) || !Editor::GetScale(pieces[i], sx, sy, sz))
            continue;
        keys.insertLast(Key(x, y, z, sx, sy, sz) + "|" + Editor::GetMaterial(pieces[i]));   // colour too: floors look alike
        lx.insertLast(x);
        ly.insertLast(y);
        lz.insertLast(z);
        lsx.insertLast(sx);
        lsy.insertLast(sy);
        lsz.insertLast(sz);
        double pitch, yaw, roll;
        Editor::GetRotation(pieces[i], pitch, yaw, roll);
        lpitch.insertLast(pitch);
        lyaw.insertLast(yaw);
        lroll.insertLast(roll);
    }
    keys.sortAsc();
    // each floor missing from its place: each loose piece the size of its first part, as that part, turned and tilted as
    // it is (a box looks the same half a turn about any of its axes: four ways); where the floor would stand then, and
    // how much of it is there
    array<double> qx(n, 0), qy(n, 0), qz(n, 0);
    array<array<double>> qrot(n);
    array<bool> moved(n, false);
    bool any = false;
    array<array<double>> flips = {{1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0}, {1.0, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, -1.0},
                                  {-1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0}, {-1.0, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 1.0}};
    for (int k = 0; k < n; k++)
    {
        if (found[k] > 0)
            continue;
        array<Part@>@ parts = MapFrame(t, k);       // the frame as it stands now (the tower isn't changed until the end)
        if (parts.length() < 2)
            continue;
        double px, py, pz;
        array<double>@ prot;
        PoseM(t, k, px, py, pz, prot);
        const Part@ first = parts[0];
        array<double>@ firstBack = MatT(RotMatrix(first.pitch, first.yaw, first.roll));
        int best = 0;
        for (uint c = 0; c < lx.length() && c < 4000; c++)
        {
            if (!Near(lsx[c], first.sx, 0.002) || !Near(lsy[c], first.sy, 0.002) || !Near(lsz[c], first.sz, 0.002))
                continue;
            array<double>@ piece = RotMatrix(lpitch[c], lyaw[c], lroll[c]);
            for (uint f = 0; f < flips.length(); f++)
            {
                // the floor's change of turn: this piece's turn (flipped one of the ways) after undoing the part's
                array<double>@ d = MatMul(MatMul(piece, flips[f]), firstBack);
                int hits = 0;
                for (uint i = 0; i < parts.length(); i++)
                {
                    double ex, ey, ez;
                    MatApply(d, parts[i].x - first.x, parts[i].y - first.y, parts[i].z - first.z, ex, ey, ez);
                    if (SortedHas(keys, Key(lx[c] + ex, ly[c] + ey, lz[c] + ez, parts[i].sx, parts[i].sy, parts[i].sz) +
                                            "|" + MatName(parts[i].material)))
                        hits++;
                }
                if (hits > best)
                {
                    best = hits;
                    double ex, ey, ez;
                    MatApply(d, px - first.x, py - first.y, pz - first.z, ex, ey, ez);
                    qx[k] = lx[c] + ex;
                    qy[k] = ly[c] + ey;
                    qz[k] = lz[c] + ez;
                    qrot[k] = MatMul(d, prot);
                }
            }
        }
        if (best * 5 < int(parts.length()) * 4)
            continue;
        double change = 0;
        for (int i = 0; i < 9; i++)
            change += Math::abs(qrot[k][i] - prot[i]);
        if (Math::abs(qx[k] - px) + Math::abs(qy[k] - py) + Math::abs(qz[k] - pz) < 1 && change < 0.001)
            continue;
        moved[k] = true;
        any = true;
    }
    if (!any)
        return false;
    // each moved floor where it was found, and the floor after it (if it wasn't moved too) back where it stood
    array<double> wasX(n), wasY(n), wasZ(n);
    array<array<double>> wasRot(n);
    for (int k = 0; k < n; k++)
    {
        array<double>@ r;
        PoseM(t, k, wasX[k], wasY[k], wasZ[k], r);
        wasRot[k] = r;
    }
    string names;
    for (int k = 0; k < n; k++)
    {
        if (!moved[k])
            continue;
        SetPose(t, k, qx[k], qy[k], qz[k], qrot[k]);
        if (k + 1 < n && !moved[k + 1])
            SetPose(t, k + 1, wasX[k + 1], wasY[k + 1], wasZ[k + 1], wasRot[k + 1]);
        names += (names == "" ? "" : ", ") + (k + 1);
    }
    Save();
    Log::Info(t.name + ": floor(s) " + names + " moved by hand; the tower follows");
    return true;
}

// A material's asset name ("MI_Env_Red_Smooth"), as Editor::GetMaterial gives it.
string MatName(int m)
{
    if (m < 0 || m >= int(MATERIALS.length()))
        return "";
    if (m == GLASS_MATERIAL)
        return GLASS_LOOK;                  // the glass plane's own
    string path = MATERIALS[m].path;
    int dot = path.findLast(".");
    return dot >= 0 ? path.substr(dot + 1) : path;
}

// Whether a piece wears the colour of another floor of this tower than the part's: then it isn't that part (floors
// moved by hand can land just where another floor's frame goes). Glass, and colours the tower doesn't use (a frame
// repainted), don't tell.
bool OtherFloorsColour(const Tower@ t, const Part@ p, const string &in pieceMaterial)
{
    if (p.material < 0 || p.material == GLASS_MATERIAL || pieceMaterial == "" || pieceMaterial == MatName(p.material))
        return false;
    for (uint k = 0; k < t.floors.length(); k++)
        if (MatName(t.floors[k].colour) == pieceMaterial)
            return true;
    return false;
}

void Survey(bool mayFollow = false)
{
    pieceIds.resize(0);
    pieceFloor.resize(0);
    pieceKind.resize(0);
    if (cur < 0)
        return;
    Tower@ t = T();
    // the frame as built now, and as older versions built it (the glass with a corner, up to 0.9.0; bottoms over the
    // strip below another floor's wall, up to 0.13.0; ...), so older frames are known too. Worked out once per shape
    // of the tower (it takes a while).
    string shape = PackTower(t);
    if (shape != frameCacheShape)
    {
        frameCacheShape = shape;
        frameCache = AllFrameShapes(t);
    }
    array<Part@>@ frame = frameCache;
    array<int>@ pieces = Editor::Pieces();
    for (uint i = 0; i < pieces.length(); i++)
    {
        double x, y, z;
        if (!Editor::GetLocation(pieces[i], x, y, z))
            continue;
        int f = FloorOfPoint(t, x, y, z);
        int kind = OBSTACLE;
        int pieceShape = -1;                     // read once, when a part could be this piece: 0 other, 1 cube, 2 glass plane
        double sx = 0, sy = 0, sz = 0;
        string material = "?";              // read once, when a part could be this piece
        for (uint j = 0; j < frame.length(); j++)
        {
            Part@ p = frame[j];
            if (!Near(p.x, x, 2) || !Near(p.y, y, 2) || !Near(p.z, z, 2))
                continue;
            if (pieceShape < 0)
            {
                string cls = Editor::PieceClass(pieces[i]);
                pieceShape = cls.findFirst("BP_Prim_Cube") >= 0 ? 1 : (cls.findFirst("MP_FlatGlassPlane") >= 0 ? 2 : 0);
                if (pieceShape == 0 || !Editor::GetScale(pieces[i], sx, sy, sz))
                    break;
            }
            if ((pieceShape == 2) != p.plane)
                continue;
            if (Near(p.sx, sx, 0.002) && Near(p.sy, sy, 0.002) && Near(p.sz, sz, 0.002))
            {
                if (material == "?")
                    material = Editor::GetMaterial(pieces[i]);
                if (OtherFloorsColour(t, p, material))
                    continue;
                kind = p.material == GLASS_MATERIAL ? GLASS_KIND : p.kind;
                f = p.floor;
                break;
            }
        }
        if (f < 0)
            continue;
        pieceIds.insertLast(pieces[i]);
        pieceFloor.insertLast(f);
        pieceKind.insertLast(kind);
    }
    // less than half the frame where the record says: the tower may have been moved by hand; follow it and look again
    // (only asked for, mayFollow, once each time the map changes: see Update)
    if (mayFollow && t.floors.length() > 0)
    {
        int frameFound = 0;
        for (uint i = 0; i < pieceKind.length(); i++)
            if (pieceKind[i] != OBSTACLE)
                frameFound++;
        if (frameFound * 2 < int(frame.length()))
        {
            int frameWanted = 0;
            for (int k = 0; k < int(t.floors.length()); k++)
                frameWanted += int(FloorFrame(t, k).length());
            if (frameFound * 2 < frameWanted)
            {
                if (FollowMovedTower(t))
                {
                    Survey(false);
                    return;
                }
            }
        }
        // single floors moved by hand
        if (FollowMovedFloors(t))
        {
            handMoved = true;
            Survey(false);
        }
    }
}

array<int>@ FloorPieces(int k, bool withFrame)
{
    array<int> ids;
    for (uint i = 0; i < pieceIds.length(); i++)
        if (pieceFloor[i] == k && (withFrame || pieceKind[i] == OBSTACLE))
            ids.insertLast(pieceIds[i]);
    return ids;
}

array<int>@ FrameOf(int k)
{
    array<int> ids;
    for (uint i = 0; i < pieceIds.length(); i++)
        if (pieceFloor[i] == k && pieceKind[i] != OBSTACLE)
            ids.insertLast(pieceIds[i]);
    return ids;
}

array<int>@ PiecesFrom(int k)
{
    array<int> ids;
    for (uint i = 0; i < pieceIds.length(); i++)
        if (pieceFloor[i] >= k)
            ids.insertLast(pieceIds[i]);
    return ids;
}

array<int>@ FramePieces(int kind)
{
    array<int> ids;
    for (uint i = 0; i < pieceIds.length(); i++)
        if (pieceKind[i] == kind || (kind == WALL && pieceKind[i] == RIM_KIND))
            ids.insertLast(pieceIds[i]);
    return ids;
}

// Moves pieces. Inside the action's undo step (Editor::BeginUndoStep) the host moves them the editor's recorded way,
// so Ctrl+Z moves them back with the rest of the action.
// A move worked out in the tower's own frame (a floor's offset, the gap between two floors), on the map.
void MoveInTower(const Tower@ t, const array<int>@ ids, double dx, double dy, double dz)
{
    double mx, my;
    TurnMove(t, dx, dy, mx, my);
    MoveBy(ids, mx, my, dz);
}

void MoveBy(const array<int>@ ids, double dx, double dy, double dz, bool record = true)
{
    if (ids.length() == 0 || Math::abs(dx) + Math::abs(dy) + Math::abs(dz) < 0.001)
        return;
    ShiftPieces(ids, dx, dy, dz);
}

// Moves each piece by itself. (Not by selecting them and moving the selection: selecting a piece the game has grouped
// with others, as it groups every prefab it spawns, takes the whole group along. Pieces an undo placed again come
// back as one group across floors, and moving one floor's of them moved the other floor too.)
void ShiftPieces(const array<int>@ ids, double dx, double dy, double dz)
{
    for (uint i = 0; i < ids.length(); i++)
    {
        double x, y, z;
        if (Editor::GetLocation(ids[i], x, y, z))
            Editor::SetLocation(ids[i], x + dx, y + dy, z + dz);
    }
}

void Remove(const array<int>@ ids)
{
    if (ids.length() == 0)
        return;
    RawRemove(ids);                 // part of the action's undo step: Ctrl+Z brings them back
}

void RawRemove(const array<int>@ ids)
{
    if (ids.length() == 0)
        return;
    array<string> noClasses;
    array<double> noTransforms;
    Editor::ReplacePieces(ids, noClasses, noTransforms, false);
}

// --- placing pieces: through the game's own prefabs ----------------------------------------------------------------

string N(double v)
{
    if (Math::abs(v) < 0.00005)
        return "0";
    return formatFloat(v, "", 0, 4);
}

class Spot
{
    double x, y, z, yaw, sx, sy, sz;
}

array<Spot>@ Spots(const array<int>@ ids)
{
    array<Spot> spots(ids.length());
    for (uint i = 0; i < ids.length(); i++)
    {
        double p, r;
        Editor::GetLocation(ids[i], spots[i].x, spots[i].y, spots[i].z);
        Editor::GetRotation(ids[i], p, spots[i].yaw, r);
        Editor::GetScale(ids[i], spots[i].sx, spots[i].sy, spots[i].sz);
    }
    return spots;
}

bool Fits(const array<Spot>@ spots, uint c, double turn, double wx, double wy, double wz, const array<Spot>@ targets)
{
    double cs = Math::cos(turn * PI / 180), sn = Math::sin(turn * PI / 180);
    for (uint j = 0; j < spots.length(); j++)
    {
        double dx = spots[j].x - spots[c].x, dy = spots[j].y - spots[c].y;
        double x = wx + dx * cs - dy * sn, y = wy + dx * sn + dy * cs, z = wz + spots[j].z - spots[c].z;
        bool on = false;
        for (uint k = 0; k < targets.length() && !on; k++)
            on = Near(x, targets[k].x, 2) && Near(y, targets[k].y, 2) && Near(z, targets[k].z, 2);
        if (!on)
            return false;
    }
    return true;
}

// Lines the spawned pieces up with the targets: tries each spawned piece the size of the first target as that
// target, and turns and moves the whole spawn once a try puts every piece on a target.
bool LineUp(const array<int>@ ids, const array<Spot>@ targets)
{
    array<Spot>@ spots = Spots(ids);
    for (uint c = 0; c < spots.length(); c++)
    {
        if (!Near(spots[c].sx, targets[0].sx, 0.002) || !Near(spots[c].sy, targets[0].sy, 0.002) ||
            !Near(spots[c].sz, targets[0].sz, 0.002))
            continue;
        double turn = NormalYaw(targets[0].yaw - spots[c].yaw);
        array<double> turns = {turn, NormalYaw(turn + 180), NormalYaw(turn + 90), NormalYaw(turn - 90)};
        for (uint t = 0; t < turns.length(); t++)
        {
            if (!Fits(spots, c, turns[t], targets[0].x, targets[0].y, targets[0].z, targets))
                continue;
            if (Math::abs(turns[t]) > 0.01)
            {
                Editor::RotatePieces(ids, spots[c].x, spots[c].y, spots[c].z, 0, 0, turns[t]);
            }
            MoveBy(ids, targets[0].x - spots[c].x, targets[0].y - spots[c].y, targets[0].z - spots[c].z, false);
            return true;
        }
    }
    return false;
}

array<Spot>@ PartSpots(const array<Part@>@ parts)
{
    array<Spot> spots(parts.length());
    for (uint i = 0; i < parts.length(); i++)
    {
        spots[i].x = parts[i].x;
        spots[i].y = parts[i].y;
        spots[i].z = parts[i].z;
        spots[i].yaw = parts[i].yaw;
        spots[i].sx = parts[i].sx;
        spots[i].sy = parts[i].sy;
        spots[i].sz = parts[i].sz;
    }
    return spots;
}

bool lastSpawnRefused = false;      // the game refused the last spawn (usually: the camera faces out of the arena)

string SpawnTrouble()
{
    return lastSpawnRefused ? "the game refused it: fly back to the tower and face the arena, then try again" :
           "the game didn't place it (see the plugin log)";
}

// Nothing selected, without touching the editor when nothing is (inside an undo step, a deselect leaves a selection
// change for the game's prefab spawn to commit, which it refuses).
void Deselect()
{
    if (Editor::Selection().length() > 0)
        Editor::Select(array<int>());
}

array<int>@ SpawnPrefab(const string &in name)
{
    // Nothing selected first: the game leaves its spawn selected, so afterwards the selection is the spawn or nothing.
    Deselect();
    string json = Prefabs::Read(name);      // kept with the action, for redoing it
    string reply;
    array<int>@ ids = Prefabs::Spawn(name, reply);
    Log::Info("prefab: " + reply);
    string ignored;
    Prefabs::Delete(name, ignored);
    lastSpawnRefused = reply.findFirst("failed") >= 0 || reply.findFirst("outside") >= 0;
    if (lastSpawnRefused)
    {
        array<int> none;
        return none;
    }
    if (ids.length() == 0)
        @ids = Editor::Selection();
    return ids;
}

// Places parts where they go, each in its material, the way the editor's palette places a piece (Editor::PlacePieces:
// recorded in the editor's history, so part of the action's undo step). An empty list when none could be placed.
array<int>@ Spawn(const array<Part@>@ parts, const string &in group = "")
{
    lastSpawnRefused = false;
    array<string> classes, materials;
    array<double> transforms;
    for (uint i = 0; i < parts.length(); i++)
    {
        const Part@ p = parts[i];
        int m = p.material >= 0 && p.material < int(MATERIALS.length()) ? p.material : 0;
        classes.insertLast(p.plane ? GLASS_PIECE : CUBE);
        materials.insertLast(p.plane ? "" : MATERIALS[m].path);
        array<double> one = {p.x, p.y, p.z, p.pitch, p.yaw, p.roll, p.sx, p.sy, p.sz};
        for (uint j = 0; j < one.length(); j++)
            transforms.insertLast(one[j]);
    }
    array<int>@ placed = Editor::PlacePieces(classes, transforms, materials, group);
    array<int> ids;
    for (uint i = 0; i < placed.length(); i++)
        if (placed[i] >= 0)
            ids.insertLast(placed[i]);
    if (ids.length() < parts.length())
        Log::Warn("placed " + ids.length() + " of " + parts.length() + " pieces");
    lastSpawnRefused = ids.length() == 0 && parts.length() > 0;
    return ids;
}

// Floor k's frame as one of the editor's groups, named after its tower and floor ("tower 1", floor 3: "tower1Floor3";
// the editor takes letters and digits only, 64 at most): saved with the map, shown in the outliner, and selecting a
// piece of it tells the plugin which tower and floor it is.
string GroupPrefix(const string &in tower)
{
    string key;
    for (uint i = 0; i < tower.length() && key.length() < 48; i++)
    {
        uint8 c = tower[i];
        if ((c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122))
            key += tower.substr(i, 1);
    }
    return (key == "" ? "tower" : key) + "Floor";
}
string GroupName(const Tower@ t, int k)
{
    return GroupPrefix(t.name) + (k + 1);
}

// Places floor k's frame. Returns false when nothing could be placed.

bool SpawnFrame(const Tower@ t, int k)
{
    array<Part@>@ parts = MapFrame(t, k);
    if (parts.length() == 0)
        return true;
    return Spawn(parts, GroupName(t, k)).length() > 0;
}

// Floors whose number changed (floorWas: the number each had before the action) get their group renamed.
void RenameGroups(const array<int>@ was, const array<int>@ rebuilt)
{
    Survey();
    for (int j = 0; j < int(T().floors.length()) && j < int(was.length()); j++)
    {
        if (was[j] < 0 || was[j] == j || rebuilt.find(j) >= 0)
            continue;
        array<int>@ frame = FrameOf(j);
        if (frame.length() == 0)
            continue;
        Editor::Select(frame);
        Editor::NameSelectionGroup(GroupName(T(), j));
    }
    Deselect();
}

// Copies pieces where they are (the editor's own duplicate pastes, which places nothing on this game build).
array<int>@ CopyInPlace(const array<int>@ sources)
{
    array<int> none;
    if (sources.length() == 0)
        return none;
    array<Spot>@ targets = Spots(sources);
    Editor::Select(sources);
    string reply;
    if (sources.length() >= 2)
    {
        if (!Prefabs::Save(TEMP_COPY, true, reply))
        {
            Log::Warn("the copy couldn't be saved as a prefab: " + reply);
            return none;
        }
    }
    else
    {
        double p, w, r, sx, sy, sz;
        Editor::GetRotation(sources[0], p, w, r);
        Editor::GetScale(sources[0], sx, sy, sz);
        string item = "{\"class\":\"" + Editor::PieceClass(sources[0]) + "\",\"transform\":{\"location\":[0,0,0],\"rotation\":[" +
                      N(p) + "," + N(w) + "," + N(r) + "],\"scale\":[" + N(sx) + "," + N(sy) + "," + N(sz) + "]}}";
        Prefabs::Write(TEMP_COPY, "{\"format\":\"BallestPrefab\",\"version\":1,\"group\":{\"rotation\":[0,0,0],\"scale\":[1,1,1]},\"items\":[" +
                                  item + "," + item + "]}");
    }
    // the game's prefab spawn refuses to run inside an undo step (measured: "The active editor changed while
    // committing the previous selection"), so the step is closed around it: a copy is more than one Ctrl+Z
    Editor::EndUndoStep();
    array<int>@ copies = SpawnPrefab(TEMP_COPY);
    Editor::BeginUndoStep("Tower Builder");
    if (copies.length() == 0)
        return none;
    if (sources.length() == 1 && copies.length() == 2)
    {
        array<int> extra = {copies[1]};
        RawRemove(extra);           // not noted: placing the copy again drops the extra one itself
        copies.removeAt(1);
    }
    if (!LineUp(copies, targets))
        Log::Warn("the copies couldn't be lined up with the originals");
    return copies;
}

// --- saving, per map ------------------------------------------------------------------------------------------------
// One string per map: towers separated by "#"; a tower is "4|name|ox|oy|oz|width|height|wall" and its floors after
// ";", each "direction,style,glass,colour,bottom".

string mapKey = "";

string KeyFor(const string &in mapName)
{
    return "towers4:" + (mapName == "" ? "(new map)" : mapName);
}

string Num(double v)
{
    return formatFloat(v, "", 0, Math::abs(v - Math::floor(v + 0.5)) < 0.0005 ? 0 : 2);
}

string PackTower(const Tower@ t)
{
    string s = "4|" + t.name + "|" + Num(t.ox) + "|" + Num(t.oy) + "|" + Num(t.oz) + "|" + Num(t.width) + "|" + Num(t.height) +
               "|" + Num(t.wall) + "|" + t.layout + "|" + Ang(t.yaw);
    for (uint k = 0; k < t.floors.length(); k++)
    {
        const Floor@ f = t.floors[k];
        string colour = f.colour < BASIC_MATERIALS || f.colour >= int(MATERIALS.length()) ? "" + f.colour : MATERIALS[f.colour].path;
        s += ";" + f.direction + "," + f.style + "," + f.glass + "," + colour + "," + (f.bottom ? "1" : "0");
        if (f.mx != 0 || f.my != 0 || f.mz != 0 || f.turn != 0 || f.pitch != 0 || f.roll != 0)
            s += "," + Num(f.mx) + "," + Num(f.my) + "," + Num(f.mz) + "," + Ang(f.turn);
        if (f.pitch != 0 || f.roll != 0)
            s += "," + Ang(f.pitch) + "," + Ang(f.roll);
    }
    return s;
}

bool UnpackTower(const string &in text, Tower@ t)
{
    array<string>@ parts = text.split(";");
    array<string>@ head = parts[0].split("|");
    if (head.length() < 8 || head[0] != "4")
        return false;
    t.name = head[1];
    t.ox = parseFloat(head[2]);
    t.oy = parseFloat(head[3]);
    t.oz = parseFloat(head[4]);
    t.width = parseFloat(head[5]);
    t.height = parseFloat(head[6]);
    t.wall = parseFloat(head[7]);
    t.layout = head.length() >= 9 ? int(parseInt(head[8])) : 0;     // saved before 0.17.0: the older frames
    t.yaw = head.length() >= 10 ? parseFloat(head[9]) : 0;
    t.floors.resize(0);
    for (uint i = 1; i < parts.length(); i++)
    {
        array<string>@ f = parts[i].split(",");
        if (f.length() < 5)
            continue;
        Floor fl;
        fl.direction = Clampi(int(parseInt(f[0])), 0, 5);
        fl.style = Clampi(int(parseInt(f[1])), 0, 2);
        fl.glass = Clampi(int(parseInt(f[2])), -1, 3);
        fl.colour = f[3].substr(0, 1) == "/" ? MaterialIndex(f[3]) : Clampi(int(parseInt(f[3])), 0, int(MATERIALS.length()) - 1);
        fl.bottom = f[4] == "1";
        if (f.length() >= 8)
        {
            fl.mx = parseFloat(f[5]);
            fl.my = parseFloat(f[6]);
            fl.mz = parseFloat(f[7]);
        }
        if (f.length() >= 9)
            fl.turn = parseFloat(f[8]);
        if (f.length() >= 11)
        {
            fl.pitch = parseFloat(f[9]);
            fl.roll = parseFloat(f[10]);
        }
        t.floors.insertLast(fl);
    }
    return t.floors.length() > 0;
}

int Clampi(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }

// A tower saved by 0.4 to 0.7 (one per map, "3|built|ox|oy|oz|floors|width|height|wall|frame|glass|rainbow"), as
// this version's text: its floors straight up, as they were built.
string FromOldTower(const string &in mapName)
{
    array<string>@ f = Storage::Get("tower3:" + (mapName == "" ? "(new map)" : mapName), "").split("|");
    if (f.length() < 12 || f[0] != "3" || f[1] != "1")
        return "";
    Tower t;
    t.name = "tower 1";
    t.ox = parseFloat(f[2]);
    t.oy = parseFloat(f[3]);
    t.oz = parseFloat(f[4]);              // the old ground's top: floor 1's base, as here
    t.width = parseFloat(f[6]);
    t.height = parseFloat(f[7]);
    t.wall = parseFloat(f[8]);
    t.layout = 0;
    int count = Clampi(int(parseInt(f[5])), 1, 300);
    for (int k = 0; k < count; k++)
    {
        Floor fl;
        fl.style = Clampi(int(parseInt(f[9])), 0, 2);
        fl.glass = Clampi(int(parseInt(f[10])), -1, 3);
        fl.colour = f[11] == "1" ? RAINBOW[k % RAINBOW.length()] : 0;
        fl.bottom = k == 0;
        t.floors.insertLast(fl);
    }
    return PackTower(t);
}

string PackAll()
{
    string s = "";
    for (uint i = 0; i < towers.length(); i++)
        s += (i > 0 ? "#" : "") + PackTower(towers[i]);
    return s;
}

array<Tower>@ UnpackAll(const string &in saved)
{
    array<Tower> list;
    if (saved == "")
        return list;
    array<string>@ parts = saved.split("#");
    for (uint i = 0; i < parts.length(); i++)
    {
        Tower t;
        if (UnpackTower(parts[i], t))
            list.insertLast(t);
    }
    return list;
}

// Saves the map's towers, and notes them as a step of the plugin's own history (for undo: see Follow undo).
void Save()
{
    string s = PackAll();
    Storage::Set(mapKey, s);
    if (histAt >= 0 && histAt < int(hist.length()) && hist[histAt] == s)
        return;
    hist.resize(histAt + 1);
    hist.insertLast(s);
    histAt = int(hist.length()) - 1;
    while (hist.length() > HISTORY)
    {
        hist.removeAt(0);
        histAt--;
    }
}

void LoadFor(const string &in mapName)
{
    building = -1;
    string key = KeyFor(mapName);
    string saved = Storage::Get(key, "");
    // a new map that was just saved under a name keeps the towers it was built with
    if (saved == "" && mapKey == KeyFor("") && mapName != "" && towers.length() > 0)
    {
        mapKey = key;
        Save();
        Storage::Set(KeyFor(""), "");
        return;
    }
    mapKey = key;
    if (saved == "")
        saved = FromOldTower(mapName);
    towers = UnpackAll(saved);
    cur = towers.length() > 0 ? 0 : -1;
    current = 0;
    hist.resize(0);
    hist.insertLast(PackAll());
    histAt = 0;
    doneSteps.resize(0);            // another map: its own history
    undoneSteps.resize(0);
    ShowPage();
    FillSetup();
}

// --- the towers' records ---------------------------------------------------------------------------------------
// The towers after each change (Save). Undo and redo take the records each action keeps (see FollowHistory).

const uint HISTORY = 40;
array<string> hist;         // the towers after each action, oldest first
int histAt = -1;            // the one in use

// A frame part, or a cube piece, as text: where it is and how big, rounded.
string Key(double x, double y, double z, double sx, double sy, double sz)
{
    return formatInt(int64(Math::floor(x + 0.5))) + "," + formatInt(int64(Math::floor(y + 0.5))) + "," +
           formatInt(int64(Math::floor(z + 0.5))) + "," + formatInt(int64(Math::floor(sx * 1000 + 0.5))) + "," +
           formatInt(int64(Math::floor(sy * 1000 + 0.5))) + "," + formatInt(int64(Math::floor(sz * 1000 + 0.5)));
}

// Every piece's place, added up (rounded, so the order the editor lists them in doesn't matter), and how many.
// With `looks`, how the pieces look too: a repaint moves nothing, and still is a change for Ctrl+Z to take back. Looks
// are read again only when the map or the editor's history moved (Fresh: always), not every frame.
string looksKey, looksPrint;

string Fingerprint(bool looks = false, bool fresh = false)
{
    array<int>@ pieces = Editor::Pieces();
    int64 sum = 0;
    for (uint i = 0; i < pieces.length(); i++)
    {
        double x, y, z;
        if (!Editor::GetLocation(pieces[i], x, y, z))
            continue;
        sum += int64(Math::floor(x * 10 + 0.5)) * 3 + int64(Math::floor(y * 10 + 0.5)) * 7 + int64(Math::floor(z * 10 + 0.5)) * 13;
        // and how it is turned: turning a floor in place keeps the sum of its pieces' places (they turn about their middle)
        double pitch, yaw, roll;
        if (Editor::GetRotation(pieces[i], pitch, yaw, roll))
            sum += int64(Math::floor(NormalYaw(yaw) * 10 + 0.5)) * 17;
    }
    string plain = "" + pieces.length() + ":" + formatInt(sum);
    if (!looks)
        return plain;
    string key = plain + "#" + Editor::HistoryMoves();
    if (fresh || key != looksKey)
    {
        int64 paint = 0;
        for (uint i = 0; i < pieces.length(); i++)
        {
            double x, y, z;
            if (!Editor::GetLocation(pieces[i], x, y, z))
                continue;
            // each piece's material, weighed by where it is: two floors swapping colours is a change too
            int64 where = (int64(Math::floor(x + 0.5)) * 31 + int64(Math::floor(y + 0.5)) * 37 + int64(Math::floor(z + 0.5)) * 41) % 1000003;
            paint += TextHash(Editor::GetMaterial(pieces[i])) * (where < 0 ? -where + 1 : where + 1);
        }
        looksKey = key;
        looksPrint = plain + ":" + formatInt(paint);
    }
    return looksPrint;
}

int64 TextHash(const string &in text)
{
    int64 h = 1469598103;
    for (uint i = 0; i < text.length(); i++)
        h = (h * 16777619 + text[i]) % 2147483647;
    return h;
}

// --- actions ------------------------------------------------------------------------------------------------------

// The map's start pad (or where a new map has it: the start is one of the map's base items, maybe not listed).
void StartPosition(double &out x, double &out y, double &out z)
{
    array<int>@ pieces = Editor::Pieces();
    for (uint i = 0; i < pieces.length(); i++)
        if (Editor::PieceClass(pieces[i]).findFirst("PlayerStart") >= 0 && Editor::GetLocation(pieces[i], x, y, z))
            return;
    x = -100;
    y = 10;
    z = 8615;
}

double Round10(double v) { return Math::floor(v / 10 + 0.5) * 10; }

// Beside the start, clear of the towers already there (each new one further along).
void NewTowerSpot(double width, double wall, double &out x, double &out y)
{
    double sx, sy, sz;
    StartPosition(sx, sy, sz);
    double step = width + 2 * wall + 2000;
    x = Round10(sx);
    y = Round10(sy + step / 2 + 1500 + towers.length() * step);
}

void Build()
{
    Tower t = ReadSetup();
    string problem = Problem(t);
    if (problem != "")
    {
        Status(problem, true);
        return;
    }
    if (Math::abs(t.ox) + Math::abs(t.oy) < 1)
        NewTowerSpot(t.width, t.wall, t.ox, t.oy);
    t.oz = GroundTop();
    t.name = "tower " + (towers.length() + 1);
    Storage::Set("defaults4", PackTower(t));
    towers.insertLast(t);
    cur = int(towers.length()) - 1;
    current = 0;
    building = cur;
    buildNext = 0;
    buildSteps = 0;
    buildFailed = false;
    Save();
    ShowPage();
    ContinueBuild();
}

// A tower is built as many floors a frame as fit in BUILD_SLICE (a floor takes the editor 50 to 70 ms, measured): up to
// about 10 floors are one undo step, a taller tower a step per frame instead of one frame past the plugin's time budget.
// -1 when no tower is being built.
int building = -1;
int buildNext = 0, buildSteps = 0;
bool buildFailed = false;
const double BUILD_SLICE = 0.6;

void ContinueBuild()
{
    if (building < 0)
        return;
    if (building >= int(towers.length()))
    {
        building = -1;
        return;
    }
    Tower@ t = towers[building];
    double start = Host::Time();
    while (buildNext < int(t.floors.length()) && Host::Time() - start < BUILD_SLICE)
    {
        if (!SpawnFrame(t, buildNext))
        {
            buildFailed = true;
            break;
        }
        buildNext++;
    }
    buildSteps++;
    int made = buildNext;
    if (!buildFailed && made < int(t.floors.length()))
    {
        Status("building " + t.name + ": " + made + " of " + t.floors.length() + " floors", false);
        return;
    }
    building = -1;
    if (buildFailed)
        Status("built " + made + " of " + t.floors.length() + " floors: " + SpawnTrouble() +
               ", then use \"rebuild frame\" on the missing floors", true);
    else
        Status("built " + t.name + ": " + made + " floors (" + (buildSteps == 1 ? "one undo step" : "" + buildSteps + " undo steps") + ")", false);
}

string FloorName(int k)
{
    return "floor " + (k + 1);
}

// Rebuilds the frames of the listed floors: the old frame pieces (found before the change) go, new ones come.
// Every floor's frame pieces as the action began (by the floor numbers then), and for each floor now, the number it had
// then (-1 for a new floor): set by an action before it changes anything, used by Reframe to check every other floor.
array<array<int>> framesBefore;
array<int> floorWas;

void NoteFramesBefore()
{
    framesBefore.resize(0);
    for (int k = 0; k < int(T().floors.length()); k++)
        framesBefore.insertLast(FrameOf(k));
}

array<string>@ PartKeys(const array<Part@>@ parts)
{
    array<string> keys;
    for (uint i = 0; i < parts.length(); i++)
        keys.insertLast(Key(parts[i].x, parts[i].y, parts[i].z, parts[i].sx, parts[i].sy, parts[i].sz));
    keys.sortAsc();
    return keys;
}

array<string>@ PieceKeys(const array<int>@ ids, array<int>@ alive)
{
    array<string> keys;
    for (uint i = 0; i < ids.length(); i++)
    {
        double x, y, z, sx, sy, sz;
        if (!Editor::GetLocation(ids[i], x, y, z) || !Editor::GetScale(ids[i], sx, sy, sz))
            continue;
        alive.insertLast(ids[i]);
        keys.insertLast(Key(x, y, z, sx, sy, sz));
    }
    keys.sortAsc();
    return keys;
}

// Rebuilds the frame of every floor not just rebuilt whose pieces no longer are what its frame should be now (a
// floor added or moved under another's bottom strip changes that bottom, for one).
// Whether floor j (numbered as now) had no frame at its place when the action began: moved away (or deleted) by hand.
// Such a floor isn't rebuilt where the tower has it: that would be a second copy beside the one that was moved.
// (A floor added by the action is never that: floorWas -1.)
array<int> leftAlone;
string afterAction = "";   // a warning shown once the action is done (after its own status)

bool MovedAway(int j)
{
    if (j < 0 || j >= int(floorWas.length()))
        return false;
    int was = floorWas[j];
    return was >= 0 && was < int(framesBefore.length()) && framesBefore[was].length() == 0 &&
           FloorFrame(T(), j).length() > 0;
}

void FixOtherFrames(const array<int>@ done)
{
    if (int(floorWas.length()) != int(T().floors.length()))
        return;
    int fixed = 0;
    for (int j = 0; j < int(T().floors.length()); j++)
    {
        int was = floorWas[j];
        if (done.find(j) >= 0 || was < 0 || was >= int(framesBefore.length()))
            continue;
        if (MovedAway(j))
        {
            if (leftAlone.find(j) < 0)
                leftAlone.insertLast(j);
            continue;
        }
        array<int> alive;
        array<string>@ now = PieceKeys(framesBefore[was], alive);
        array<string>@ should = PartKeys(MapFrame(T(), j));
        bool same = now.length() == should.length();
        for (uint i = 0; i < now.length() && same; i++)
            same = now[i] == should[i];
        if (same)
            continue;
        Remove(alive);
        SpawnFrame(T(), j);
        fixed++;
    }
    if (fixed > 0)
        Log::Info("also rebuilt the frames of " + fixed + " other floor(s)");
    if (leftAlone.length() > 0)
    {
        string names;
        for (uint i = 0; i < leftAlone.length(); i++)
            names += (i > 0 ? ", " : "") + (leftAlone[i] + 1);
        afterAction = "floor(s) " + names + " weren't where the tower has them (moved by hand?), so they were left as " +
                      "they are: move them back, or use \"rebuild frame\" on them";
        leftAlone.resize(0);
    }
    floorWas.resize(0);
}

bool Reframe(const array<int>@ oldFrame, const array<int>@ floorsToFrame)
{
    // The old frames go in one removal (-1 only separates floors in the list): the plugin's undo places them again
    // from a prefab of them all (materials included), as one piece, so nothing can swap.
    array<int> all;
    for (uint i = 0; i < oldFrame.length(); i++)
        if (oldFrame[i] >= 0)
            all.insertLast(oldFrame[i]);
    Remove(all);
    for (uint i = 0; i < floorsToFrame.length(); i++)
    {
        int k = floorsToFrame[i];
        if (MovedAway(k))
        {
            leftAlone.insertLast(k);
            continue;
        }
        if (k >= 0 && k < int(T().floors.length()) && !SpawnFrame(T(), k))
        {
            Status("the frame of " + FloorName(k) + " wasn't rebuilt: " + SpawnTrouble() + ", then use \"rebuild frame\"", true);
            return false;
        }
    }
    array<int> was = floorWas;     // FixOtherFrames clears it
    FixOtherFrames(floorsToFrame);
    RenameGroups(was, floorsToFrame);
    return true;
}

// floorWas for an action that keeps the floor numbers.
void SameFloors()
{
    floorWas.resize(0);
    for (int k = 0; k < int(T().floors.length()); k++)
        floorWas.insertLast(k);
}

void AddFrameIds(array<int>@ into, int k)
{
    array<int>@ ids = FrameOf(k);
    if (into.length() > 0)
        into.insertLast(-1);        // a new floor's group (see Reframe)
    for (uint i = 0; i < ids.length(); i++)
        into.insertLast(ids[i]);
}

// This floor's look changed: its frame again (and its neighbours', whose open sides depend on it only through
// direction, so only this one).
void ApplyFloorLook()
{
    // the old frame is found first, from the floor's settings as they were
    Survey();
    NoteFramesBefore();
    array<int> old;
    AddFrameIds(old, current);
    Floor@ f = T().floors[current];
    f.style = styleBox.selected < 0 ? SHAFT : styleBox.selected;
    f.glass = glassBox.selected <= 0 ? -1 : glassBox.selected - 1;
    f.colour = chosenColour >= 0 && chosenColour < int(MATERIALS.length()) ? chosenColour : f.colour;
    f.bottom = bottomBox.checked;
    array<int> again = {current};
    SameFloors();
    Save();
    if (Reframe(old, again))
        Status("rebuilt " + FloorName(current) + "'s frame: " + STYLE_NAMES[f.style] + ", " + MATERIALS[f.colour].name +
               (f.glass >= 0 ? ", glass " + GLASS_NAMES[f.glass + 1] : "") + (f.bottom ? ", solid bottom" : ""), false);
}

// A new floor after the current one, joined in `direction`; the floors after it move along by one floor that way.
void AddFloor(int direction)
{
    Tower@ t = T();
    int k = current;
    double dx, dy, dz;
    Offset(t, direction, dx, dy, dz);
    if (direction == DOWN)
    {
        double x, y, z;
        FloorAt(t, k, x, y, z);
        if (z + dz < t.oz - 1 || !AboveWater(t, k + 1, dz))
        {
            Status("a floor down from " + FloorName(k) + " would go below floor 1, into the water", true);
            return;
        }
    }
    Survey();
    NoteFramesBefore();
    array<int>@ after = PiecesFrom(k + 1);
    array<int> old;
    AddFrameIds(old, k);            // its open sides (and bottom, going down) change
    AddFrameIds(old, k + 1);        // so do the next floor's (it now joins the new one)
    Floor f;
    f.direction = direction;
    f.style = t.floors[k].style;
    f.glass = t.floors[k].glass;
    f.colour = RAINBOW[(k + 1) % RAINBOW.length()];
    f.bottom = direction != UP;     // sideways and down floors have something to land on
    if (direction == DOWN)
        t.floors[k].bottom = false; // the way down is open
    double bx = 0, by = 0, bz = 0;
    if (k + 1 < int(t.floors.length()))
        FloorAt(t, k + 1, bx, by, bz);
    t.floors.insertAt(k + 1, f);
    if (k + 2 < int(t.floors.length()))
    {
        double ax, ay, az;
        FloorAt(t, k + 2, ax, ay, az);
        MoveInTower(t, after, ax - bx, ay - by, az - bz);
    }
    current = k + 1;
    array<int> again = {k, k + 1, k + 2};
    floorWas.resize(0);
    for (int j = 0; j < int(t.floors.length()); j++)
        floorWas.insertLast(j <= k ? j : (j == k + 1 ? -1 : j - 1));
    Save();
    if (Reframe(old, again))
        Status("added " + FloorName(current) + " (" + DIRECTION_NAMES[direction] + " of " + FloorName(k) + ")" +
               (after.length() > 0 ? "; " + after.length() + " piece(s) after it moved along" : ""), false);
    Deselect();
}

// The current floor joins the one before it another way: it and every floor after it move.
void Turn(int direction)
{
    Tower@ t = T();
    int k = current;
    if (k == 0)
    {
        Status("floor 1 doesn't join anything; move the whole tower instead", true);
        return;
    }
    if (t.floors[k].direction == direction)
    {
        Status(FloorName(k) + " already goes " + DIRECTION_NAMES[direction], false);
        return;
    }
    double ox, oy, oz, nx, ny, nz;
    Offset(t, t.floors[k].direction, ox, oy, oz);
    Offset(t, direction, nx, ny, nz);
    if (!AboveWater(t, k, nz - oz))
    {
        Status(FloorName(k) + " can't go " + DIRECTION_NAMES[direction] + ": it would go below floor 1, into the water", true);
        return;
    }
    Survey();
    NoteFramesBefore();
    array<int>@ moving = PiecesFrom(k);
    array<int> old;
    AddFrameIds(old, k - 1);
    AddFrameIds(old, k);
    int was = t.floors[k].direction;
    double bx, by, bz;
    FloorAt(t, k, bx, by, bz);
    t.floors[k].direction = direction;
    if (direction != UP)
        t.floors[k].bottom = true;
    else
        t.floors[k].bottom = false; // stacked on the one before: the shaft goes on, no floor between
    // the floor before: open below when this one goes down, closed again (if it needs a floor) when it stops
    if (direction == DOWN)
        t.floors[k - 1].bottom = false;
    else if (was == DOWN)
        t.floors[k - 1].bottom = k - 1 == 0 || Sideways(t.floors[k - 1].direction) || t.floors[k - 1].direction == DOWN;
    double ax, ay, az;
    FloorAt(t, k, ax, ay, az);
    MoveInTower(t, moving, ax - bx, ay - by, az - bz);
    array<int> again = {k - 1, k};
    SameFloors();
    Save();
    if (Reframe(old, again))
        Status(FloorName(k) + " now goes " + DIRECTION_NAMES[direction] + " of " + FloorName(k - 1) + "; " + moving.length() +
               " piece(s) moved with it", false);
    Deselect();
}

int deleteArmed = -1;
double deleteArmedAt = 0;

void DeleteFloor()
{
    Tower@ t = T();
    int k = current;
    if (t.floors.length() < 2)
    {
        Status("a tower needs a floor; use \"delete tower\" to remove it", true);
        return;
    }
    if (deleteArmed != k || Host::Time() - deleteArmedAt > 4)
    {
        deleteArmed = k;
        deleteArmedAt = Host::Time();
        Status("press delete floor again to delete " + FloorName(k) + " and everything in it", true);
        return;
    }
    deleteArmed = -1;
    Survey();
    NoteFramesBefore();
    array<int>@ gone = FloorPieces(k, true);
    array<int>@ after = PiecesFrom(k + 1);
    for (int i = int(after.length()) - 1; i >= 0; i--)
        if (gone.find(after[i]) >= 0)
            after.removeAt(i);
    array<int> old;
    AddFrameIds(old, k - 1);
    AddFrameIds(old, k + 1);
    // the floors after move back to where the chain puts them without this floor (hand-moved offsets included)
    double bx, by, bz;
    FloorAt(t, k + 1, bx, by, bz);
    Remove(gone);
    // a floor gone from below the one before: that one closes again (if it needs a floor), unless the floor now after
    // it goes down too
    if (k >= 1 && t.floors[k].direction == DOWN && !(k + 1 < int(t.floors.length()) && t.floors[k + 1].direction == DOWN))
        t.floors[k - 1].bottom = k - 1 == 0 || Sideways(t.floors[k - 1].direction) || t.floors[k - 1].direction == DOWN;
    if (k + 1 < int(t.floors.length()))
        t.floors[k + 1].turn += t.floors[k].turn;
    t.floors.removeAt(k);
    if (k == 0)
    {
        t.floors[0].direction = UP;
        t.floors[0].bottom = true;
    }
    double ax, ay, az;
    FloorAt(t, k, ax, ay, az);
    MoveInTower(t, after, ax - bx, ay - by, az - bz);
    if (current >= int(t.floors.length()))
        current = int(t.floors.length()) - 1;
    array<int> again = {k - 1, k};
    floorWas.resize(0);
    for (int j = 0; j < int(t.floors.length()); j++)
        floorWas.insertLast(j < k ? j : j + 1);
    Save();
    if (Reframe(old, again))
        Status("deleted floor " + (k + 1) + " (" + gone.length() + " piece(s)); " + after.length() + " moved back", false);
    Deselect();
}

void SelectFloor(bool withFrame)
{
    Survey();
    array<int>@ ids = FloorPieces(current, withFrame);
    Editor::Select(ids);
    Status(ids.length() == 0 ? "nothing in " + FloorName(current) + (withFrame ? "" : " but the frame") :
           "selected " + ids.length() + " piece(s) in " + FloorName(current), false);
}

// The selection goes from the floor it is in to the current one, keeping its place within the floor.
void MoveSelectionHere()
{
    array<int>@ selection = Editor::Selection();
    if (selection.length() == 0)
    {
        Status("select something to move to " + FloorName(current), true);
        return;
    }
    double x, y, z;
    Editor::GetLocation(selection[0], x, y, z);
    int from = FloorOfPoint(T(), x, y, z);
    if (from < 0)
    {
        Status("the selection isn't in a floor of " + T().name, true);
        return;
    }
    if (from == current)
    {
        Status("the selection is already in " + FloorName(current), false);
        return;
    }
    double ax, ay, az, bx, by, bz;
    FloorAt(T(), from, ax, ay, az);
    FloorAt(T(), current, bx, by, bz);
    MoveInTower(T(), selection, bx - ax, by - ay, bz - az);
    Status("moved " + selection.length() + " piece(s) from " + FloorName(from) + " to " + FloorName(current), false);
}

void CopyToNext()
{
    if (current >= int(T().floors.length()) - 1)
    {
        Status("there's no next floor to copy to (add one first)", true);
        return;
    }
    Survey();
    array<int>@ ids = FloorPieces(current, false);
    if (ids.length() == 0)
    {
        Status("nothing in " + FloorName(current) + " to copy (the frame isn't copied)", true);
        return;
    }
    array<int>@ copies = CopyInPlace(ids);
    if (copies.length() == 0)
    {
        Status("nothing copied: " + SpawnTrouble(), true);
        return;
    }
    double ax, ay, az, bx, by, bz;
    FloorAt(T(), current, ax, ay, az);
    FloorAt(T(), current + 1, bx, by, bz);
    MoveInTower(T(), copies, bx - ax, by - ay, bz - az);
    Editor::Select(copies);
    current++;
    Status("copied " + copies.length() + " piece(s) to " + FloorName(current), false);
}

void SelectFrame(int kind)
{
    Survey();
    array<int>@ ids = FramePieces(kind);
    Editor::Select(ids);
    string what = kind == GROUND_KIND ? "bottom" : "wall";
    Status(ids.length() == 0 ? "no " + what + " pieces found where " + T().name + "'s are" :
           "selected " + ids.length() + " " + what + " piece(s) of " + T().name + ": paint them in the details panel", ids.length() == 0);
}

// Moves the current tower (its frame and everything in it) so floor 1's bottom middle is at (x, y), on the water.
void MoveTower(double x, double y)
{
    Survey();
    Tower@ t = T();
    double dx = x - t.ox, dy = y - t.oy, dz = GroundTop() - t.oz;
    if (Math::abs(dx) + Math::abs(dy) + Math::abs(dz) < 1)
    {
        Status(t.name + " is already there", false);
        return;
    }
    MoveBy(pieceIds, dx, dy, dz);
    Deselect();
    t.ox = x;
    t.oy = y;
    t.oz = GroundTop();
    Save();
    Status("moved " + t.name + " and " + pieceIds.length() + " piece(s) (one undo step)", false);
}

void MoveTowerToView()
{
    float w, h;
    double x, y, z, nx, ny, nz;
    int surface;
    if (!UI::ScreenSize(w, h) || !Camera::Pick(w / 2, h / 2, x, y, z, nx, ny, nz, surface))
    {
        Status("aim the middle of the screen at where the tower should stand", true);
        return;
    }
    MoveTower(Round10(x), Round10(y));
}

// Deletes the current tower: every piece in it (its frame and everything built inside), and the tower itself.
// Pressed twice, like deleting a floor.
int deleteTowerArmed = -1;
double deleteTowerArmedAt = 0;

void DeleteTower()
{
    string name = T().name;
    if (deleteTowerArmed != cur || Host::Time() - deleteTowerArmedAt > 4)
    {
        deleteTowerArmed = cur;
        deleteTowerArmedAt = Host::Time();
        Status("press delete tower again to delete " + name + " and everything in it", true);
        return;
    }
    deleteTowerArmed = -1;
    Survey();
    uint count = pieceIds.length();
    Remove(pieceIds);
    Deselect();
    towers.removeAt(cur);
    cur = towers.length() > 0 ? 0 : -1;
    current = 0;
    Save();
    ShowPage();
    FillSetup();
    Status("deleted " + name + " (" + count + " piece(s), one undo step)", false);
}

// --- the editor tab ---------------------------------------------------------------------------------------------------

UI::Window@ page;
int setupView, towerView;

UI::TextInput@ floorsBox, widthBox, heightBox, wallBox, xBox, yBox;
UI::Dropdown@ setupStyleBox, setupGlassBox;
UI::CheckBox@ rainbowBox;
UI::Button@ fromViewButton, besideStartButton, buildButton, cancelButton;
UI::Text@ setupInfo, waterInfo;

UI::Text@ towerLabel, towerInfo, floorLabel, floorInfo, statusText;
UI::Button@ prevTowerButton, nextTowerButton, newTowerButton, prevButton, nextButton, applyButton, deleteButton,
    selectButton, selectAllButton, moveButton, copyButton, wallsButton, groundButton, moveViewButton, moveStartButton,
    forgetButton, turnLeftButton, turnRightButton, renameButton;
UI::TextInput@ renameBox;
UI::Dropdown@ styleBox, glassBox;
UI::Text@ colourName;

// The colours and materials as swatches (a dropdown can only name them): each a small button filled with roughly how
// it looks, its name on hover, a ring on the one picked. Index = MATERIALS index.
array<UI::Button@> swatches;      // a pool: the current category's materials, the rest hidden
int chosenColour = 2;
int shownCategory = 0;
UI::Dropdown@ materialBox;
const uint SWATCH_POOL = 20;

void Swatches()
{
    @materialBox = page.AddDropdown(200);
    materialBox.AddOption("basic");
    materialBox.selected = 0;
    Styled(materialBox);
    page.NewRow();
    swatches.resize(0);
    for (uint i = 0; i < SWATCH_POOL; i++)
    {
        UI::Button@ b = page.AddIconButton("");
        b.SetSize(56, 32);
        b.SetCornerRadius(8);
        if (i % 4 != 0)
            b.SetGapBefore(6);
        swatches.insertLast(b);
        if (i % 4 == 3)                 // four to a row: the editor tab is narrow and buttons are wider than asked
            page.NewRow();
    }
    page.NewRow();
}

// The picked swatch ringed, its name beside "colour".
void ShowSwatches()
{
    if (shownCategory < 0 || shownCategory >= int(categoryMaterials.length()))
        shownCategory = 0;
    const array<int>@ list = categoryMaterials[shownCategory];
    for (uint i = 0; i < swatches.length(); i++)
    {
        UI::Button@ b = swatches[i];
        b.visible = i < list.length();
        if (i >= list.length())
            continue;
        int m = list[i];
        b.SetTooltip(MATERIALS[m].name);
        // every swatch covered edge to edge (SetIconFill: no padding, so all are the same size and four fit a row) by
        // its material's look: its preview picture, else the texture it draws with tinted with its colour, else its
        // plain colour (a white picture tinted). The picked one drawn a little in from the edges, lime round it.
        const array<float>@ c = materialColours[m < int(materialColours.length()) ? m : 0];
        string preview = m < int(materialPreviews.length()) ? materialPreviews[m] : "";
        string surface = m < int(materialSurfaces.length()) ? materialSurfaces[m] : "";
        b.SetIconFill(true);
        if (preview != "")
        {
            b.icon = preview;
            b.SetTextColor(1, 1, 1, 1);
        }
        else
        {
            b.icon = surface != "" ? surface : Plugins::Folder() + "white.png";
            b.SetTextColor(c[0], c[1], c[2], c[3]);
        }
        bool picked = m == chosenColour;
        b.SetIconInset(picked ? 3 : 0);
        if (picked)
            b.SetBackground(0.434f, 0.839f, 0, 1);
        else
            b.SetBackground(c[0], c[1], c[2], c[3]);
    }
    if (materialBox.selected != shownCategory)
        materialBox.selected = shownCategory;
    colourName.text = chosenColour >= 0 && chosenColour < int(MATERIALS.length()) ? MATERIALS[chosenColour].name : "";
}

// The category the picked material is in (the first: basic ones are in a library category too).
int CategoryOf(int m)
{
    for (uint c = 0; c < categoryMaterials.length(); c++)
        if (categoryMaterials[c].find(m) >= 0)
            return int(c);
    return 0;
}
UI::CheckBox@ bottomBox;
array<UI::Button@> addButtons, turnButtons;

UI::Text@ Muted(UI::Text@ t)
{
    t.SetColor(0.62f, 0.64f, 0.68f, 1);
    return t;
}

// --- the look: the game's own (Cocogoose, dark rounded cards, lime for what matters) ----------------------------------
const string FONT = "/Game/UI/Fonts/CocogoosePro.CocogoosePro";
const float CARD_TEXT = 268;            // a card's inside width in the narrow editor tab

void StartSection(const string &in title)
{
    page.StartCard();
    UI::Text@ t = page.AddText(title, 13);
    t.SetFont(FONT, "Regular");
    t.SetColor(0.434f, 0.839f, 0, 1);
    page.NewRow();
}

void EndSection()
{
    page.EndCard();
}

// A button: plain (dark), main (lime, for the action a section is for) or danger (red).
const int PLAIN = 0, MAIN = 1, DANGER = 2;

UI::Button@ Btn(const string &in label, int kind = PLAIN, const string &in tip = "")
{
    UI::Button@ b = page.AddButton(label);
    b.SetFont(FONT, "Regular");
    b.SetCornerRadius(7);
    if (kind == MAIN)
    {
        b.SetBackground(0.434f, 0.839f, 0, 1);
        b.SetTextColor(0.04f, 0.05f, 0.06f, 1);
    }
    else if (kind == DANGER)
    {
        b.SetBackground(0.55f, 0.09f, 0.08f, 1);
        b.SetTextColor(1, 0.9f, 0.88f, 1);
    }
    else
    {
        b.SetBackground(0.2f, 0.215f, 0.25f, 1);
        b.SetTextColor(0.92f, 0.93f, 0.95f, 1);
    }
    if (tip != "")
        b.SetTooltip(tip);
    return b;
}

// A round arrow button for stepping through towers and floors.
UI::Button@ Arrow(const string &in label, const string &in tip)
{
    UI::Button@ b = Btn(label, PLAIN, tip);
    b.SetCornerRadius(14);
    return b;
}

UI::Text@ Label(const string &in text, float width)
{
    UI::Text@ t = page.AddText(text, 14);
    t.SetWidth(width);
    t.SetColor(0.8f, 0.82f, 0.86f, 1);
    return t;
}

UI::TextInput@ Field(const string &in label, const string &in hint)
{
    Label(label, 120);
    UI::TextInput@ box = page.AddTextInput(0, hint, 14);
    box.clearOnSubmit = false;
    page.NewRow();
    return box;
}

UI::Text@ Wrapped(const string &in text, float size)
{
    UI::Text@ t = Muted(page.AddText(text, size));
    t.SetWrap(true);
    t.SetWidth(CARD_TEXT);
    page.NewRow();
    return t;
}

void Styled(UI::Dropdown@ d)
{
    d.SetStyle(0.13f, 0.14f, 0.17f, 1, 0.24f, 0.26f, 0.3f, 0.92f, 0.93f, 0.95f, 0.434f, 0.839f, 0);
}

UI::Dropdown@ Choice(const string &in label, const array<string>@ options)
{
    Label(label, 90);
    UI::Dropdown@ d = page.AddDropdown(170);
    for (uint i = 0; i < options.length(); i++)
        d.AddOption(options[i]);
    d.selected = 0;
    Styled(d);
    page.NewRow();
    return d;
}

UI::CheckBox@ Check(const string &in label)
{
    UI::CheckBox@ c = page.AddCheckBox(label, 14);
    c.SetColor(0.8f, 0.82f, 0.86f, 1);
    page.NewRow();
    return c;
}

// The six directions in pairs, two to a row (the tab is narrow): up and down, north and south, west and east.
// Index = direction.
void DirectionButtons(array<UI::Button@>@ into, const string &in what)
{
    into.resize(DIRECTION_NAMES.length());
    array<int> order = {UP, DOWN, 2, 4, 3, 1};      // up down / north south / west east
    for (uint i = 0; i < order.length(); i++)
    {
        int d = order[i];
        @into[d] = Btn(DIRECTION_NAMES[d], PLAIN, what + " " + DIRECTION_NAMES[d]);
        if (i % 2 == 1)
            page.NewRow();
    }
}

void BuildPage()
{
    @page = UI::CreateWindow();
    page.DockInEditorTab(Plugins::Folder() + "tab.png");
    page.SetBackground(0, 0, 0, 0);
    page.SetCardBackground(0.105f, 0.115f, 0.14f, 0.96f);
    page.SetFont(FONT, "Semilight");
    page.SetPadding(10, 8);

    // --- a new tower
    setupView = page.StartView();
    page.SetScrolling(setupView, true);
    UI::Text@ title = page.AddText("new tower", 26);
    title.SetFont(FONT, "Regular");
    page.NewRow();
    Wrapped("Cube floors standing on the water. Build it straight up, then add, turn and restyle floors one by one. "
            "5000 is 100 studs.", 13);

    StartSection("shape");
    @floorsBox = Field("floors", "10");
    @widthBox = Field("width inside", "5000");
    @heightBox = Field("floor height", "5000");
    @wallBox = Field("wall thickness", "100");
    @setupStyleBox = Choice("frame", STYLE_NAMES);
    @setupGlassBox = Choice("glass", GLASS_NAMES);
    setupGlassBox.selected = 4;
    @rainbowBox = Check("a colour per floor");
    rainbowBox.checked = true;
    EndSection();

    StartSection("where (middle of floor 1)");
    Label("x", 18);
    @xBox = page.AddTextInput(90, "0", 14);
    Label("y", 18).SetGapBefore(16);
    @yBox = page.AddTextInput(90, "0", 14);
    xBox.clearOnSubmit = false;
    yBox.clearOnSubmit = false;
    page.NewRow();
    @fromViewButton = Btn("here", PLAIN, "where you're looking: aim at a spot in the middle of the screen");
    @besideStartButton = Btn("by the start", PLAIN, "next to the map's start pad");
    page.NewRow();
    @waterInfo = Wrapped("", 12);
    EndSection();

    @setupInfo = Wrapped("", 13);
    @buildButton = Btn("build tower", MAIN);
    @cancelButton = Btn("back", PLAIN, "back to the towers");
    page.NewRow();

    // --- the towers
    towerView = page.StartView();
    page.SetScrolling(towerView, true);

    StartSection("tower");
    @prevTowerButton = Arrow(" < ", "previous tower");
    @towerLabel = page.AddText("", 17);
    towerLabel.SetFont(FONT, "Regular");
    towerLabel.SetWidth(150);
    towerLabel.SetAlign(1);
    @nextTowerButton = Arrow(" > ", "next tower");
    page.NewRow();
    @towerInfo = Muted(page.AddText("", 12));
    towerInfo.SetWidth(CARD_TEXT);
    towerInfo.SetAlign(1);
    page.NewRow();
    @newTowerButton = Btn("+ new tower");
    @forgetButton = Btn("delete", DANGER, "delete the tower and everything in it (press twice)");
    page.NewRow();
    @moveViewButton = Btn("move here", PLAIN, "move the tower (and everything in it) to where you're looking");
    @moveStartButton = Btn("to start", PLAIN, "move the tower (and everything in it) next to the start pad");
    page.NewRow();
    @turnLeftButton = Btn("turn left", PLAIN, "turn the tower (and everything in it) a quarter turn to the left, about floor 1");
    @turnRightButton = Btn("turn right", PLAIN, "turn the tower (and everything in it) a quarter turn to the right, about floor 1");
    page.NewRow();
    @renameBox = page.AddTextInput(150, "new name", 14);
    renameBox.clearOnSubmit = false;
    @renameButton = Btn("rename", PLAIN, "rename the tower (its floors' groups too)");
    page.NewRow();
    EndSection();

    StartSection("floor");
    @prevButton = Arrow(" < ", "previous floor (Page Down)");
    @floorLabel = page.AddText("", 20);
    floorLabel.SetFont(FONT, "Regular");
    floorLabel.SetWidth(150);
    floorLabel.SetAlign(1);
    @nextButton = Arrow(" > ", "next floor (Page Up)");
    page.NewRow();
    @floorInfo = Muted(page.AddText("", 12));
    floorInfo.SetWidth(CARD_TEXT);
    floorInfo.SetAlign(1);
    page.NewRow();
    EndSection();

    StartSection("frame");
    @styleBox = Choice("style", STYLE_NAMES);
    @glassBox = Choice("glass", GLASS_NAMES);
    Label("material", 90);
    @colourName = page.AddText("", 14);
    colourName.SetColor(0.92f, 0.93f, 0.95f, 1);
    page.NewRow();
    Swatches();
    @bottomBox = Check("solid bottom");
    @applyButton = Btn("rebuild frame", MAIN, "rebuild this floor's frame with these settings");
    page.NewRow();
    EndSection();

    StartSection("add a floor after this one");
    DirectionButtons(addButtons, "add a floor");
    EndSection();

    StartSection("join the floor before");
    DirectionButtons(turnButtons, "this floor goes");
    Wrapped("the floors after it move along", 12);
    @deleteButton = Btn("delete floor", DANGER, "delete this floor (press twice); the floors after it move back");
    page.NewRow();
    EndSection();

    StartSection("pieces");
    @selectButton = Btn("select", PLAIN, "select your pieces on this floor");
    @selectAllButton = Btn("+ frame", PLAIN, "select this floor's pieces and its frame");
    page.NewRow();
    @moveButton = Btn("move selection here", PLAIN, "move the selected pieces to this floor");
    page.NewRow();
    @copyButton = Btn("copy to next floor", PLAIN, "copy this floor's pieces to the next floor");
    page.NewRow();
    EndSection();

    StartSection("paint the whole tower");
    @wallsButton = Btn("walls", PLAIN, "select every wall; then pick a material in the details panel");
    @groundButton = Btn("floors & ceilings", PLAIN, "select every floor and ceiling; then pick a material in the details panel");
    page.NewRow();
    EndSection();

    @statusText = page.AddText("", 13);
    statusText.SetWrap(true);
    statusText.SetWidth(CARD_TEXT + 20);

    Editor::AddHotkey("/Game/Art/UI/Textures/KeyboardMouse/keyboard_page_up.keyboard_page_up", "tower: next floor");
    Editor::AddHotkey("/Game/Art/UI/Textures/KeyboardMouse/keyboard_page_down.keyboard_page_down", "tower: previous floor");
}

bool setupShown = false;

void ShowPage()
{
    page.ShowView(cur < 0 || setupShown ? setupView : towerView);
}

void FillSetup()
{
    Tower t;
    UnpackTower(Storage::Get("defaults4", ""), t);
    floorsBox.value = "" + (t.floors.length() > 0 ? t.floors.length() : 10);
    widthBox.value = Num(t.width);
    heightBox.value = Num(t.height);
    wallBox.value = Num(t.wall);
    xBox.value = "0";
    yBox.value = "0";
}

// The current floor's settings into the frame controls.
int filledFor = -1;

void FillFloor()
{
    if (cur < 0)
        return;
    int key = cur * 1000 + current;
    if (key == filledFor)
        return;
    filledFor = key;
    const Floor@ f = T().floors[current];
    styleBox.selected = f.style;
    glassBox.selected = f.glass + 1;
    chosenColour = f.colour;
    shownCategory = CategoryOf(chosenColour);
    ShowSwatches();
    bottomBox.checked = f.bottom;
}

double Read(UI::TextInput@ box, double fallback)
{
    string s = box.typed;
    if (s == "")
        return fallback;
    double v = parseFloat(s);
    return v == v ? v : fallback;
}

Tower ReadSetup()
{
    Tower t;
    int count = int(Read(floorsBox, 10));
    t.width = Read(widthBox, 5000);
    t.height = Read(heightBox, 5000);
    t.wall = Read(wallBox, 100);
    t.ox = Read(xBox, 0);
    t.oy = Read(yBox, 0);
    t.oz = GroundTop();
    int style = setupStyleBox.selected < 0 ? SHAFT : setupStyleBox.selected;
    int glass = setupGlassBox.selected <= 0 ? -1 : setupGlassBox.selected - 1;
    for (int k = 0; k < count && k < 300; k++)
    {
        Floor f;
        f.direction = UP;
        f.style = style;
        f.glass = glass;
        f.colour = rainbowBox.checked ? RAINBOW[k % RAINBOW.length()] : 0;
        f.bottom = k == 0;
        t.floors.insertLast(f);
    }
    return t;
}

void FromView()
{
    float w, h;
    double x, y, z, nx, ny, nz;
    int surface;
    if (!UI::ScreenSize(w, h) || !Camera::Pick(w / 2, h / 2, x, y, z, nx, ny, nz, surface))
    {
        Status("nothing in the middle of the screen: aim at where the tower should stand", true);
        return;
    }
    xBox.value = Num(Round10(x));
    yBox.value = Num(Round10(y));
    Status("the tower will stand where you were looking", false);
}

void Status(const string &in text, bool bad)
{
    statusText.text = text;
    if (bad)
        statusText.SetColor(1, 0.35f, 0.3f, 1);
    else
        statusText.SetColor(0.8f, 0.82f, 0.86f, 1);
    if (bad)
        Log::Warn(text);
    else
        Log::Info(text);
}

double infoAt = 0;

void RefreshInfo()
{
    if (Host::Time() < infoAt)
        return;
    infoAt = Host::Time() + 0.5;
    if (cur < 0 || setupShown)
    {
        waterInfo.text = "floor 1 stands right on the water (its floor at z " + Num(GroundTop()) +
                         "; the water's height is in this plugin's settings). Leave x and y at 0 to build beside the start.";
        Tower t = ReadSetup();
        string problem = Problem(t);
        setupInfo.text = problem != "" ? problem : Num(t.floors.length() * t.height) + " tall";
        return;
    }
    Survey();
    int mine = 0;
    for (uint i = 0; i < pieceIds.length(); i++)
        if (pieceKind[i] == OBSTACLE)
            mine++;
    Tower@ t = T();
    towerLabel.text = t.name + " (" + (cur + 1) + "/" + towers.length() + ")";
    towerInfo.text = "" + t.floors.length() + " floors, " + mine + " of your pieces inside";
    floorLabel.text = "floor " + (current + 1) + " / " + t.floors.length();
    floorInfo.text = "" + FloorPieces(current, false).length() + " pieces here, " +
                     (current == 0 ? "the first floor" : DIRECTION_NAMES[t.floors[current].direction] + " of floor " + current);
}

// --- guides -------------------------------------------------------------------------------------------------------

int guideAll = 0, guideCurrent = 0;
string guideLook = "";

void RemoveGuides()
{
    if (guideAll > 0)
        Draw::Remove(guideAll);
    if (guideCurrent > 0)
        Draw::Remove(guideCurrent);
    guideAll = guideCurrent = 0;
}

// A floor's box: its bottom and top squares, and (for `edges`) its corners between.
void Box(array<double>@ pairs, double cx, double cy, double cz, double z0, double z1, double half, bool edges,
         const array<double>@ rot)
{
    uint start = pairs.length();
    BoxUnturned(pairs, cx, cy, z0, z1, half, edges);
    for (uint i = start; i + 2 < pairs.length(); i += 3)
    {
        double wx, wy, wz;
        MatApply(rot, pairs[i] - cx, pairs[i + 1] - cy, pairs[i + 2] - cz, wx, wy, wz);
        pairs[i] = cx + wx;
        pairs[i + 1] = cy + wy;
        pairs[i + 2] = cz + wz;
    }
}

void BoxUnturned(array<double>@ pairs, double cx, double cy, double z0, double z1, double half, bool edges)
{
    array<double> xs = {-half, half, half, -half};
    array<double> ys = {-half, -half, half, half};
    for (int i = 0; i < 4; i++)
    {
        int j = (i + 1) % 4;
        for (int level = 0; level < 2; level++)
        {
            double z = level == 0 ? z0 : z1;
            pairs.insertLast(cx + xs[i]); pairs.insertLast(cy + ys[i]); pairs.insertLast(z);
            pairs.insertLast(cx + xs[j]); pairs.insertLast(cy + ys[j]); pairs.insertLast(z);
        }
        if (edges)
        {
            pairs.insertLast(cx + xs[i]); pairs.insertLast(cy + ys[i]); pairs.insertLast(z0);
            pairs.insertLast(cx + xs[i]); pairs.insertLast(cy + ys[i]); pairs.insertLast(z1);
        }
    }
}

void UpdateGuides(bool shown)
{
    string look = shown && cur >= 0 && ShowGuides ? PackTower(T()) + "#" + current + "#" + Host::MapNumber() : "";
    if (look == guideLook)
        return;
    guideLook = look;
    RemoveGuides();
    if (look == "")
        return;
    Tower@ t = T();
    double inset = Half(t) - 10;
    array<double> all, here;
    for (int k = 0; k < int(t.floors.length()); k++)
    {
        double x, y, z;
        array<double>@ rot;
        PoseM(t, k, x, y, z, rot);
        if (k == current)
            Box(here, x, y, z, z + 3, z + t.height - 3, inset, true, rot);
        else
            Box(all, x, y, z, z + 3, z + t.height - 3, inset, false, rot);
    }
    if (all.length() > 0)
        guideAll = Draw::Segments(all, 4, 0.15f, 0.45f, 1.0f, false, 0.45f);
    guideCurrent = Draw::Segments(here, 7, 1.0f, 0.6f, 0.05f, true, 0.9f);
}

// --- the floor counter in test runs -------------------------------------------------------------------------------------

UI::Window@ counter;
UI::Text@ counterText, counterSub;
int counterFloor = -2;
double counterSince = 0;
int counterBest = -1;

void BuildCounter()
{
    @counter = UI::CreateWindow();
    counter.SetAnchor(0.5f, 0);
    counter.SetPivot(0.5f, 0);
    counter.SetOffset(0, 130);
    counter.SetBackground(0, 0, 0, 0.45f);
    counter.SetCornerRadius(10);
    counter.SetPadding(16, 6);
    @counterText = counter.AddText("", 24);
    counterText.SetAlign(1);
    counter.NewRow();
    @counterSub = Muted(counter.AddText("", 13));
    counterSub.SetAlign(1);
    counter.movable = true;
    counter.visible = false;
}

void UpdateCounter()
{
    bool testing = Editor::IsTesting();
    double x, y, z;
    bool on = TestCounter && testing && cur >= 0 && Race::BallPosition(x, y, z);
    counter.visible = on;
    if (!testing)
    {
        counterFloor = -2;
        counterBest = -1;
        return;
    }
    if (!on)
        return;
    int f = FloorOfPoint(T(), x, y, z - 50);        // the ball's middle is 50 above what it rolls on
    if (f != counterFloor)
    {
        counterFloor = f;
        counterSince = Host::Time();
        if (f > counterBest)
            counterBest = f;
    }
    if (f < 0)
    {
        counterText.text = "outside " + T().name;
        counterSub.text = counterBest >= 0 ? "highest: " + FloorName(counterBest) : "";
        return;
    }
    counterText.text = "FLOOR " + (f + 1) + " / " + T().floors.length();
    counterSub.text = formatFloat(Host::Time() - counterSince, "", 0, 1) + " s here" +
                      (counterBest > f ? "  ·  highest: " + FloorName(counterBest) : "");
}

// --- main loop --------------------------------------------------------------------------------------------------------

string lastMap = "\n";
array<int> lastSelection;

void Main()
{
    BuildPage();
    BuildCounter();
    mapKey = KeyFor("");
    LoadFor("");
    Log::Info("tower builder ready");
}

void OnDisabled()
{
    RemoveGuides();
}

// Selecting a piece inside a tower makes that tower and floor the current ones.
void FollowTheSelection()
{
    if (!FollowSelection || cur < 0)
        return;
    array<int>@ selection = Editor::Selection();
    if (selection.length() == 0 || (lastSelection.length() > 0 && selection[0] == lastSelection[0] &&
                                    selection.length() == lastSelection.length()))
    {
        lastSelection = selection;
        return;
    }
    lastSelection = selection;
    // a tower's floor by its group's name: wherever it has been moved to (the record follows it: Survey)
    string group = Editor::SelectionGroupName();
    for (uint i = 0; i < towers.length() && group != ""; i++)
    {
        string prefix = GroupPrefix(towers[i].name);
        if (group.findFirst(prefix) != 0)
            continue;
        int n = int(parseInt(group.substr(prefix.length())));
        if (n >= 1 && n <= int(towers[i].floors.length()))
        {
            cur = int(i);
            current = n - 1;
            Survey();
            return;
        }
    }
    double x, y, z;
    if (!Editor::GetLocation(selection[0], x, y, z))
        return;
    for (uint i = 0; i < towers.length(); i++)
    {
        int f = FloorOfPoint(towers[i], x, y, z);
        if (f >= 0)
        {
            cur = int(i);
            current = f;
            return;
        }
    }
}

void Update(float dt)
{
    UpdateCounter();
    bool open = Editor::IsOpen() && !Editor::IsTesting();
    if (!Editor::IsOpen())
    {
        UpdateGuides(false);
        return;
    }
    LoadPalette();
    string name = Editor::MapName();
    if (name != lastMap)
    {
        lastMap = name;
        LoadFor(name);
    }
    UpdateGuides(open);
    if (!open)
        return;
    FollowHistory();
    FollowTheSelection();
    if (cur >= int(towers.length()))
        cur = int(towers.length()) - 1;
    if (cur >= 0 && current >= int(T().floors.length()))
        current = int(T().floors.length()) - 1;
    FillFloor();
    RefreshInfo();

    // the map changed (by hand, by an undo, or by the last action): is the tower, or a floor of it, somewhere else now?
    // Looked at here, between actions, never in the middle of one.
    // Only once it has stayed so for a moment with the mouse up: not while a piece is being dragged (that changes
    // the map every frame, and following it then rebuilt frames under the gizmo).
    string mapNow = Fingerprint();
    if (mapNow != lastMap2)
    {
        lastMap2 = mapNow;
        mapStillSince = Host::Time();
    }
    if (mapNow != checkedMap && cur >= 0 && building < 0 && Host::Time() - mapStillSince > 0.4 && !Input::Down(Input::MouseLeft))
    {
        checkedMap = mapNow;
        Survey(true);
    }
    if (handMoved && cur >= 0 && building < 0)
    {
        handMoved = false;
        string fixBefore = Fingerprint(true);
        string fixRecord = PackAll();
        Editor::BeginUndoStep("Tower Builder");
        Survey(false);
        NoteFramesBefore();
        SameFloors();
        array<int> none;
        FixOtherFrames(none);
        Editor::EndUndoStep();
        NoteAction(fixBefore, fixRecord);
        Status("followed the floor(s) you moved; the frames around them were fixed", false);
    }

    // whatever a button does to the map is one step of the editor's undo history: one Ctrl+Z takes it all back
    string before = Fingerprint(true);
    string recordBefore = PackAll();
    Editor::BeginUndoStep("Tower Builder");
    HandleButtons();
    Editor::EndUndoStep();
    NoteAction(before, recordBefore);
    if (afterAction != "")
    {
        Status(afterAction, true);
        afterAction = "";
    }
}

// --- following the editor's undo and redo ---------------------------------------------------------------------------
// Each action is one step of the editor's own history (Editor::BeginUndoStep), so Ctrl+Z and Ctrl+Y are the game's.
// The plugin's record of the towers isn't in that history, so each action keeps the record before and after it, and
// the map's fingerprint before and after; when the editor takes a step (Editor::HistoryMoves), the plugin looks for
// the action whose "before" (undo) or "after" (redo) the map now is, for a few frames (the step may land a frame
// later), and takes that record.
class Done
{
    string printBefore, printAfter, recordBefore, recordAfter;
}
array<Done> doneSteps, undoneSteps;
int movesSeen = -1;
int lookFrames = 0;

void NoteAction(const string &in before, const string &in recordBefore)
{
    string after = Fingerprint(true, true);
    string recordAfter = PackAll();
    if (after == before)
        return;                 // nothing in the map changed: nothing for Ctrl+Z to take back
    Done d;
    d.printBefore = before;
    d.printAfter = after;
    d.recordBefore = recordBefore;
    d.recordAfter = recordAfter;
    doneSteps.insertLast(d);
    while (doneSteps.length() > 60)
        doneSteps.removeAt(0);
    undoneSteps.resize(0);
    movesSeen = Editor::HistoryMoves();
}

void UseRecord(const string &in record)
{
    towers = UnpackAll(record);
    Storage::Set(mapKey, record);
    hist.resize(0);
    hist.insertLast(record);
    histAt = 0;
    // a redo brings back a tower an undo took (none was current then): it is the current one again
    if (cur >= int(towers.length()) || (cur < 0 && towers.length() > 0))
        cur = int(towers.length()) - 1;
    if (cur >= 0 && current >= int(T().floors.length()))
        current = int(T().floors.length()) - 1;
    filledFor = -1;
    setupShown = false;
    ShowPage();
}

void FollowHistory()
{
    int moves = Editor::HistoryMoves();
    if (movesSeen < 0)
        movesSeen = moves;
    if (moves != movesSeen)
    {
        movesSeen = moves;
        lookFrames = 10;
    }
    if (lookFrames <= 0)
        return;
    lookFrames--;
    string print = Fingerprint(true, true);
    if (doneSteps.length() > 0 && print == doneSteps[doneSteps.length() - 1].printBefore)
    {
        Done d = doneSteps[doneSteps.length() - 1];
        doneSteps.removeLast();
        undoneSteps.insertLast(d);
        UseRecord(d.recordBefore);
        lookFrames = 0;
        Status("undid the tower builder's last change", false);
    }
    else if (undoneSteps.length() > 0 && print == undoneSteps[undoneSteps.length() - 1].printAfter)
    {
        Done d = undoneSteps[undoneSteps.length() - 1];
        undoneSteps.removeLast();
        doneSteps.insertLast(d);
        UseRecord(d.recordAfter);
        lookFrames = 0;
        Status("redid the tower builder's last change", false);
    }
}

void HandleButtons()
{
    if (building >= 0)
    {
        ContinueBuild();        // the buttons wait until the tower stands
        return;
    }
    if (cur < 0 || setupShown)
    {
        if (fromViewButton.Clicked())
            FromView();
        if (besideStartButton.Clicked())
        {
            double x, y;
            Tower t = ReadSetup();
            NewTowerSpot(t.width, t.wall, x, y);
            xBox.value = Num(x);
            yBox.value = Num(y);
            Status("the tower will stand beside the start", false);
        }
        if (buildButton.Clicked())
        {
            setupShown = false;
            Build();
        }
        if (cancelButton.Clicked() && cur >= 0)
        {
            setupShown = false;
            ShowPage();
        }
        return;
    }

    if (!Editor::Typing())
    {
        if (Input::Pressed(Input::PageUp) && current < int(T().floors.length()) - 1)
            current++;
        if (Input::Pressed(Input::PageDown) && current > 0)
            current--;
    }
    if (prevTowerButton.Clicked() && towers.length() > 0)
    {
        cur = (cur + int(towers.length()) - 1) % int(towers.length());
        current = 0;
    }
    if (nextTowerButton.Clicked() && towers.length() > 0)
    {
        cur = (cur + 1) % int(towers.length());
        current = 0;
    }
    if (newTowerButton.Clicked())
    {
        setupShown = true;
        FillSetup();
        ShowPage();
        return;
    }
    if (prevButton.Clicked() && current > 0)
        current--;
    if (nextButton.Clicked() && current < int(T().floors.length()) - 1)
        current++;
    if (materialBox.Changed())
    {
        shownCategory = materialBox.selected;
        ShowSwatches();
    }
    for (uint i = 0; i < swatches.length(); i++)
        if (swatches[i].Clicked() && shownCategory < int(categoryMaterials.length()) &&
            i < categoryMaterials[shownCategory].length())
        {
            chosenColour = categoryMaterials[shownCategory][i];
            ShowSwatches();
            Status(MATERIALS[chosenColour].name + ": press \"rebuild frame\" to paint " + FloorName(current) + " with it", false);
        }
    if (applyButton.Clicked())
        ApplyFloorLook();
    for (uint i = 0; i < addButtons.length(); i++)
        if (addButtons[i].Clicked())
            AddFloor(int(i));
    for (uint i = 0; i < turnButtons.length(); i++)
        if (turnButtons[i].Clicked())
            Turn(int(i));
    if (deleteButton.Clicked())
        DeleteFloor();
    if (selectButton.Clicked())
        SelectFloor(false);
    if (selectAllButton.Clicked())
        SelectFloor(true);
    if (moveButton.Clicked())
        MoveSelectionHere();
    if (copyButton.Clicked())
        CopyToNext();
    if (wallsButton.Clicked())
        SelectFrame(WALL);
    if (groundButton.Clicked())
        SelectFrame(GROUND_KIND);
    if (moveViewButton.Clicked())
        MoveTowerToView();
    if (moveStartButton.Clicked())
    {
        double sx, sy, sz;
        StartPosition(sx, sy, sz);
        MoveTower(Round10(sx), Round10(sy + Outer(T()) + 1500));
    }
    if (forgetButton.Clicked())
        DeleteTower();
    if (turnLeftButton.Clicked())
        TurnTower(-90);
    if (turnRightButton.Clicked())
        TurnTower(90);
    if (renameButton.Clicked())
        RenameTower(renameBox.typed);
}

// Turns the tower about floor 1's middle, everything in it along (the editor's own turn of each piece, so one undo
// step). Its floors stay as they are in its own frame: only how it stands on the map changes.
void TurnTower(double degrees)
{
    Survey();
    Tower@ t = T();
    Editor::RotatePieces(pieceIds, t.ox, t.oy, t.oz, 0, 0, degrees);
    t.yaw = NormalYaw(t.yaw + degrees);
    Save();
    Deselect();
    Status("turned " + t.name + " a quarter " + (degrees > 0 ? "right" : "left") + " (" + pieceIds.length() + " piece(s))", false);
}

// A name the towers' saved text can hold: no | ; # (they separate its parts), at most 32 letters.
string CleanName(const string &in typed)
{
    string name;
    for (uint i = 0; i < typed.length() && name.length() < 32; i++)
    {
        string c = typed.substr(i, 1);
        if (c != "|" && c != ";" && c != "#")
            name += c;
    }
    while (name.length() > 0 && name.substr(0, 1) == " ")
        name = name.substr(1);
    while (name.length() > 0 && name.substr(name.length() - 1, 1) == " ")
        name = name.substr(0, name.length() - 1);
    return name;
}

// Renames the current tower, and every floor's group to go with it ("<name> - floor N").
void RenameTower(const string &in typed)
{
    string name = CleanName(typed);
    if (name == "")
    {
        Status("type a name first", true);
        return;
    }
    for (uint i = 0; i < towers.length(); i++)
        if (int(i) != cur && towers[i].name == name)
        {
            Status("another tower is already called " + name, true);
            return;
        }
    Survey();
    Tower@ t = T();
    string old = t.name;
    t.name = name;
    for (int k = 0; k < int(t.floors.length()); k++)
    {
        array<int>@ frame = FrameOf(k);
        if (frame.length() == 0)
            continue;
        Editor::Select(frame);
        Editor::NameSelectionGroup(GroupName(t, k));
    }
    Deselect();
    Save();
    renameBox.value = "";
    Status("renamed " + old + " to " + name, false);
}
