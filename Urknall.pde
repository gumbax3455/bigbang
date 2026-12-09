// ================================================================
//   U R K N A L L  –  interaktive Big-Bang-Simulation
//   Processing 4 (Java-Modus) · Renderer: P2D
// ----------------------------------------------------------------
//   Klick            -> Urknall auslösen
//   Danach:
//   Linke Maus halten   Materie zu einem Planeten verdichten
//                       (lange halten = Stern)
//   Ziehen & loslassen  Schwung geben – wie eine Steinschleuder,
//                       die Flugbahn wird vorher angezeigt
//   Rechte Maus         Schwarzes Loch erschaffen
//   Mittlere Maus / W   Gravitationswelle
//   G                   Spiralgalaxie an der Mausposition
//   T Spuren · P Pause · C Aufräumen · S Screenshot
//   R Neustart · H Hilfe ein/aus · F FPS-Anzeige
//
//   Was passiert von selbst:
//   - Planeten sammeln Sternenstaub ein und wachsen
//   - ab einer bestimmten Masse zündet ein Planet zum Stern
//   - zu schwere Sterne explodieren als Supernova
//     (manchmal bleibt ein Schwarzes Loch zurück)
//   - Himmelskörper, die zusammenstoßen, verschmelzen
// ================================================================

final float G              = 5.0;
final float STAR_MASS      = 600;
final float SUPERNOVA_MASS = 1500;
final int   MAX_PARTICLES  = 9000;
final float LAUNCH         = 0.035;   // Stärke der Steinschleuder
final float GALAXY_SPIN    = 0.006;   // Drehgeschwindigkeit der Galaxien

ArrayList<Particle>  particles  = new ArrayList<Particle>();
ArrayList<Particle>  spawnQueue = new ArrayList<Particle>();
ArrayList<Body>      bodies     = new ArrayList<Body>();
ArrayList<BlackHole> holes      = new ArrayList<BlackHole>();
ArrayList<Ring>      rings      = new ArrayList<Ring>();
ArrayList<Nebula>    nebulae    = new ArrayList<Nebula>();
ArrayList<Message>   messages   = new ArrayList<Message>();
BgStar[] bgStars;

PImage glow;
PFont  fontTitle, fontMid, fontSmall;

// --- Performance: Nebel werden in eine kleine Ebene gerendert und hochskaliert,
//     das Strömungsfeld wird in einem groben Raster zwischengespeichert.
final int NEBULA_SCALE = 4;   // Nebel-Ebene in 1/4 Auflösung (Nebel sind ohnehin weich)
final int FLOW_CELL    = 32;  // Rastergröße des Strömungsfelds in Pixeln
PGraphics nebulaLayer;
boolean nebulaReady = false;
float[] flowX, flowY;
int flowCols, flowRows;

int   state = 0;            // 0 = Singularität, 1 = Implosion, 2 = Universum
int   tick = 0, stateTick = 0, universeStart = 0;
float cx, cy;
float flash = 0, shake = 0;
boolean trails = false, showHelp = true, paused = false, showFps = false;
Body  preview = null;       // Planet, der gerade mit der Maus geformt wird

color HOT   = #FF9A4A;
color WHITE = #FFF6E8;
color[] palette  = { #7CC8FF, #B47CFF, #FF6EC8, #FFAA55, #5A8CFF, #6EFFD8, #FFE6A0 };
color[] PL_LIGHT = { #E8A070, #70B8FF, #F0D090, #D0F0FF, #A8F090, #D0A0FF, #FF8080 };
color[] PL_DARK  = { #5A2A1A, #102050, #6A4020, #3A6080, #1A4A20, #301860, #501018 };

String[] helpKeys  = { "Linke Maus halten", "Ziehen & loslassen", "Rechte Maus", "Mittlere Maus / W", "G", "T P C S R H F" };
String[] helpTexts = { "Planet formen – länger halten = Stern",
                       "Schwung geben (Flugbahn wird angezeigt)",
                       "Schwarzes Loch erschaffen",
                       "Gravitationswelle auslösen",
                       "Spiralgalaxie an der Mausposition",
                       "Spuren · Pause · Aufräumen · Screenshot · Neustart · Hilfe · FPS" };

// ================================================================
void setup() {
  fullScreen(P2D);
  // size(1280, 800, P2D);   // <- stattdessen nutzen für Fenster-Modus
  smooth(4);                 // falls es immer noch ruckelt: smooth(2) – sieht fast gleich aus
  frameRate(60);
  imageMode(CENTER);
  cursor(CROSS);
  glow      = makeGlow(128);
  textureMode(NORMAL);
  nebulaLayer = createGraphics(max(1, width / NEBULA_SCALE), max(1, height / NEBULA_SCALE), P2D);
  flowCols = width / FLOW_CELL + 2;
  flowRows = height / FLOW_CELL + 2;
  flowX = new float[flowCols * flowRows];
  flowY = new float[flowCols * flowRows];
  fontTitle = createFont("SansSerif", 56, true);
  fontMid   = createFont("SansSerif", 18, true);
  fontSmall = createFont("SansSerif", 14, true);
  resetUniverse();
}

void resetUniverse() {
  particles.clear(); spawnQueue.clear(); bodies.clear(); holes.clear();
  rings.clear(); nebulae.clear(); messages.clear();
  preview = null; flash = 0; shake = 0; paused = false;
  state = 0; stateTick = tick;
  cx = width / 2.0; cy = height / 2.0;

  bgStars = new BgStar[380];
  for (int i = 0; i < bgStars.length; i++) bgStars[i] = new BgStar();

  // Quantenfluktuationen rund um die Singularität
  for (int i = 0; i < 500; i++) {
    float a   = random(TWO_PI);
    float rad = 15 + pow(random(1), 2) * 90;
    float sp  = rad * 0.1 * random(0.85, 1.05);
    Particle p = new Particle(cx + cos(a) * rad, cy + sin(a) * rad, sin(a) * sp, -cos(a) * sp,
                              random(0.4, 0.9), palette[(int) random(palette.length)]);
    p.cool = 1;
    particles.add(p);
  }
}

void draw() {
  if (!paused) update();
  render();
}

// ================================================================
//   SIMULATION
// ================================================================
void update() {
  tick++;
  if (state == 1 && tick - stateTick > 50) bigBang();
  if (state == 2 && tick - universeStart == 300)
    say("Tipp: Linke Maustaste gedrückt halten – Materie verdichtet sich zu einem Planeten", #BFD4FF);

  if (preview != null) {
    preview.grow(0.5 + preview.mass * 0.02);
    emitCorona(preview);
  }

  updateBodies();
  updateParticles();

  for (Particle p : spawnQueue) {
    if (particles.size() < MAX_PARTICLES) particles.add(p);
    else particles.set((int) random(particles.size()), p);
  }
  spawnQueue.clear();

  for (int i = rings.size() - 1; i >= 0; i--) {
    Ring r = rings.get(i);
    r.update();
    if (r.life <= 0) rings.remove(i);
  }
  for (int i = messages.size() - 1; i >= 0; i--)
    if (tick - messages.get(i).born > 260) messages.remove(i);
  for (Nebula n : nebulae) n.update();
  for (BlackHole h : holes) { h.rot -= 0.025; h.pulse *= 0.94; }

  flash *= 0.9;
  shake *= 0.9;
}

float currentDrag() {
  if (state == 0) return 1.0;
  if (state == 1) return 0.88;
  float age = tick - universeStart;
  if (age < 60) return 0.955;
  return lerp(0.955, 0.999, constrain((age - 60) / 240.0, 0, 1));
}

void updateFlowField() {
  float nt = tick * 0.003;
  for (int j = 0; j < flowRows; j++) {
    for (int i = 0; i < flowCols; i++) {
      float ang = noise(i * FLOW_CELL * 0.0022, j * FLOW_CELL * 0.0022, nt) * TWO_PI * 2;
      flowX[j * flowCols + i] = cos(ang) * 0.35;
      flowY[j * flowCols + i] = sin(ang) * 0.35;
    }
  }
}

void updateParticles() {
  float drag = currentDrag();
  if (state == 2 && tick % 8 == 0) updateFlowField();

  for (int i = particles.size() - 1; i >= 0; i--) {
    Particle p = particles.get(i);
    float ax = 0, ay = 0;

    if (state < 2) {
      // Vor dem Urknall: alles kreist um die Singularität
      float k = (state == 1) ? 0.05 : 0.01;
      ax = (cx - p.x) * k;
      ay = (cy - p.y) * k;
      if (state == 1) p.heat = min(1, p.heat + 0.02);
    } else {
      boolean inGalaxy = false;

      // Planeten & Sterne
      for (int j = 0; j < bodies.size(); j++) {
        Body b = bodies.get(j);
        float dx = b.x - p.x, dy = b.y - p.y, d2 = dx * dx + dy * dy;
        if (d2 < b.r * b.r) { p.dead = true; b.grow(0.08); break; }
        float d = sqrt(d2), f = G * b.mass / (d2 + 300);
        ax += dx / d * f;
        ay += dy / d * f;
        if (b.isStar()) {
          float hz = b.r * 5;
          if (d < hz) p.heat = max(p.heat, 0.8 * (1 - d / hz));
        }
      }

      // Der Planet, der gerade geformt wird, saugt ebenfalls Staub an
      if (!p.dead && preview != null) {
        float dx = preview.x - p.x, dy = preview.y - p.y, d2 = dx * dx + dy * dy;
        if (d2 < preview.r * preview.r) { p.dead = true; preview.grow(0.08); }
        else {
          float d = sqrt(d2), f = G * (preview.mass + 150) / (d2 + 300);
          ax += dx / d * f;
          ay += dy / d * f;
        }
      }

      // Schwarze Löcher – mit Akkretionswirbel
      for (int j = 0; j < holes.size() && !p.dead; j++) {
        BlackHole h = holes.get(j);
        float dx = h.x - p.x, dy = h.y - p.y, d2 = dx * dx + dy * dy;
        if (d2 < h.r * h.r * 1.6) { p.dead = true; h.mass += 0.3; h.updateRadius(); break; }
        float d = sqrt(d2);
        if (h.galactic && d < h.zone) {
          // Galaxie: dreht sich fast wie eine Scheibe, damit die Spiralarme lange sichtbar bleiben
          float tx = -dy / d, ty = dx / d;
          float vt = p.vx * tx + p.vy * ty;
          float target = GALAXY_SPIN * d * (1 + 0.25 * (1 - d / h.zone));
          float k = 0.04 * (1 - d / h.zone);
          ax += dx * GALAXY_SPIN * GALAXY_SPIN + tx * (target - vt) * k;
          ay += dy * GALAXY_SPIN * GALAXY_SPIN + ty * (target - vt) * k;
          inGalaxy = true;
          continue;
        }
        float f = G * h.mass / (d2 + 200);
        float reach = sq(h.r * (h.galactic ? 22 : 14));
        if (d2 > reach) f *= sq(reach / d2);   // außerhalb der Reichweite fällt die Kraft schnell ab
        ax += dx / d * f;
        ay += dy / d * f;
        float zone = h.r * 14;
        if (!h.galactic && d < zone) {
          float tx = -dy / d, ty = dx / d;               // Richtung der Umlaufbahn
          float vt = p.vx * tx + p.vy * ty;
          float vc = sqrt(G * h.mass * d / (d2 + 200)) * 0.85;
          float k  = 0.02 * (1 - d / zone);
          ax += tx * (vc - vt) * k;
          ay += ty * (vc - vt) * k;
          p.heat = max(p.heat, 1 - d / zone);
        }
      }

      // Kosmisches Netz: sanftes Strömungsfeld aus Perlin-Noise (nicht innerhalb von Galaxien)
      if (!inGalaxy) {
        int fi = constrain((int) (p.x / FLOW_CELL), 0, flowCols - 1);
        int fj = constrain((int) (p.y / FLOW_CELL), 0, flowRows - 1);
        int idx = fj * flowCols + fi;
        ax += (flowX[idx] - p.vx) * 0.0015;
        ay += (flowY[idx] - p.vy) * 0.0015;
      }
    }

    if (p.dead) { removeParticle(i); continue; }

    float am = sqrt(ax * ax + ay * ay);
    if (am > 3) { ax *= 3 / am; ay *= 3 / am; }
    p.vx = (p.vx + ax) * drag * p.friction;
    p.vy = (p.vy + ay) * drag * p.friction;
    if (p.friction < 1) p.friction = 1 - (1 - p.friction) * 0.985;
    p.x += p.vx;
    p.y += p.vy;
    p.heat *= p.cool;

    if (p.life > 0 && --p.life == 0) { removeParticle(i); continue; }

    if (state == 2) {
      if (p.x < -20) p.x += width + 40;  else if (p.x > width + 20)  p.x -= width + 40;
      if (p.y < -20) p.y += height + 40; else if (p.y > height + 20) p.y -= height + 40;
    }
  }
}

void removeParticle(int i) {
  int last = particles.size() - 1;
  particles.set(i, particles.get(last));
  particles.remove(last);
}

void addParticle(Particle p) {
  spawnQueue.add(p);
}

void updateBodies() {
  int n = bodies.size();

  // Gravitation zwischen den Himmelskörpern
  for (int i = 0; i < n; i++) {
    Body a = bodies.get(i);
    for (int j = i + 1; j < n; j++) {
      Body b = bodies.get(j);
      float dx = b.x - a.x, dy = b.y - a.y;
      float d2 = dx * dx + dy * dy + 100;
      float d = sqrt(d2);
      float f = G / d2;
      a.vx += dx / d * f * b.mass;  a.vy += dy / d * f * b.mass;
      b.vx -= dx / d * f * a.mass;  b.vy -= dy / d * f * a.mass;
    }
  }

  // Schwarze Löcher ziehen Himmelskörper an – und verschlingen sie
  for (Body b : bodies) {
    for (BlackHole h : holes) {
      float dx = h.x - b.x, dy = h.y - b.y;
      float d2 = dx * dx + dy * dy;
      float d = sqrt(d2) + 0.001;
      if (d < h.r + b.r * 0.4) { swallow(h, b); break; }
      float f = min(G * h.mass / (d2 + 400) * 0.6, 2.0);
      float reach = sq(h.r * 25);
      if (d2 > reach) f *= reach / d2;
      b.vx += dx / d * f;
      b.vy += dy / d * f;
    }
  }

  // Bewegung
  for (Body b : bodies) {
    if (b.dead) continue;
    b.x += b.vx;
    b.y += b.vy;
    b.spin += 0.01;
    if (b.x < -b.r) b.x += width + 2 * b.r;  else if (b.x > width + b.r)  b.x -= width + 2 * b.r;
    if (b.y < -b.r) b.y += height + 2 * b.r; else if (b.y > height + b.r) b.y -= height + 2 * b.r;
    emitCorona(b);
  }

  // Kollisionen -> Verschmelzung
  for (int i = 0; i < bodies.size(); i++) {
    Body a = bodies.get(i);
    if (a.dead) continue;
    for (int j = i + 1; j < bodies.size(); j++) {
      Body b = bodies.get(j);
      if (b.dead) continue;
      float dx = b.x - a.x, dy = b.y - a.y, rr = a.r + b.r;
      if (dx * dx + dy * dy < rr * rr) {
        merge(a, b);
        if (a.dead) break;
      }
    }
  }

  // Supernovae
  for (int i = 0; i < bodies.size(); i++) {
    Body b = bodies.get(i);
    if (!b.dead && b.mass >= SUPERNOVA_MASS) supernova(b);
  }

  for (int i = bodies.size() - 1; i >= 0; i--) if (bodies.get(i).dead) bodies.remove(i);
}

// ================================================================
//   EREIGNISSE
// ================================================================
void bigBang() {
  state = 2;
  universeStart = tick;
  updateFlowField();
  particles.clear();
  flash = 255;
  shake = 28;

  float diag = dist(0, 0, width, height);
  float vmax = diag / 34.0;
  float[] jets = new float[7];
  for (int j = 0; j < jets.length; j++) jets[j] = random(TWO_PI);

  for (int i = 0; i < 7000; i++) {
    float a;
    if (random(1) < 0.35) a = jets[(int) random(jets.length)] + randomGaussian() * 0.12;
    else a = random(TWO_PI);
    float s = pow(random(1), 0.6) * vmax + 0.3;
    float swirl = 0.18 * sin(a * 5 + s * 0.05);
    float vx = cos(a) * s - sin(a) * s * swirl;
    float vy = sin(a) * s + cos(a) * s * swirl;
    float off = random(4);
    Particle p = new Particle(cx + cos(a) * off, cy + sin(a) * off, vx, vy, 1,
                              palette[(int) random(palette.length)]);
    p.cool = random(0.978, 0.992);
    particles.add(p);
  }

  rings.add(new Ring(cx, cy, 0, 38, 0.012, 6, #FFFFFF));
  rings.add(new Ring(cx, cy, 0, 24, 0.009, 4, #FFC080));
  rings.add(new Ring(cx, cy, 0, 14, 0.007, 3, #A080FF));
  rings.add(new Ring(cx, cy, 0,  8, 0.006, 2, #60C0FF));

  float big = max(width, height);
  for (int i = 0; i < 9; i++)
    nebulae.add(new Nebula(random(width), random(height), random(0.3, 0.7) * big, random(20, 38)));

  say("Der Urknall – Raum, Zeit und Materie entstehen", #FFE6C8);
}

void ignite(Body b) {
  flash = max(flash, 50);
  color sc = b.starColor();
  rings.add(new Ring(b.x, b.y, b.r, 6, 0.02, 3, sc));
  rings.add(new Ring(b.x, b.y, b.r, 3.5, 0.015, 2, #FFFFFF));
  for (int i = 0; i < 200; i++) {
    float a = random(TWO_PI), sp = random(2, 9);
    Particle p = new Particle(b.x + cos(a) * b.r, b.y + sin(a) * b.r,
                              b.vx + cos(a) * sp, b.vy + sin(a) * sp, 1, sc);
    p.friction = 0.95;
    addParticle(p);
  }
  say("Ein neuer Stern ist entzündet!", #FFD890);
}

void supernova(Body b) {
  b.dead = true;
  flash = max(flash, 170);
  shake = max(shake, 18);
  color sc = b.starColor();
  for (int i = 0; i < 1500; i++) {
    float a = random(TWO_PI);
    float sp = pow(random(1), 0.5) * 16 + 1;
    color base = random(1) < 0.5 ? sc : palette[(int) random(palette.length)];
    Particle p = new Particle(b.x + cos(a) * b.r * 0.5, b.y + sin(a) * b.r * 0.5,
                              b.vx + cos(a) * sp, b.vy + sin(a) * sp, 1, base);
    p.friction = 0.97;
    p.cool = random(0.98, 0.993);
    addParticle(p);
  }
  rings.add(new Ring(b.x, b.y, b.r, 22, 0.012, 5, #FFFFFF));
  rings.add(new Ring(b.x, b.y, b.r, 14, 0.010, 3, sc));
  rings.add(new Ring(b.x, b.y, b.r,  8, 0.008, 2, #FF70C0));
  nebulae.add(new Nebula(b.x, b.y, random(280, 450), random(35, 55)));

  if (random(1) < 0.6) {
    holes.add(new BlackHole(b.x, b.y, 1800, false));
    say("SUPERNOVA! Aus dem Sternenrest entsteht ein Schwarzes Loch", #FF9AD0);
  } else {
    say("SUPERNOVA! Die Sternenasche wird zu neuem Sternenstaub", #FF9AD0);
  }
}

void merge(Body a, Body b) {
  Body big   = a.mass >= b.mass ? a : b;
  Body small = (big == a) ? b : a;
  float total = a.mass + b.mass;
  float relV  = dist(a.vx, a.vy, b.vx, b.vy);
  float ix = small.x, iy = small.y;

  big.x  = (a.x  * a.mass + b.x  * b.mass) / total;
  big.y  = (a.y  * a.mass + b.y  * b.mass) / total;
  big.vx = (a.vx * a.mass + b.vx * b.mass) / total;
  big.vy = (a.vy * a.mass + b.vy * b.mass) / total;
  small.dead = true;
  color dc = small.isStar() ? small.starColor() : small.c1;
  big.grow(small.mass);

  // Trümmer spritzen auf der Einschlagseite heraus
  float base = atan2(iy - big.y, ix - big.x);
  int count = (int) constrain(40 + relV * 30 + small.mass * 0.3, 40, 450);
  for (int i = 0; i < count; i++) {
    float ang = base + randomGaussian() * 0.9;
    float sp  = random(1, 3 + relV * 1.2);
    Particle p = new Particle(big.x + cos(ang) * (big.r + 2), big.y + sin(ang) * (big.r + 2),
                              big.vx + cos(ang) * sp, big.vy + sin(ang) * sp, 1,
                              random(1) < 0.6 ? dc : big.c1);
    p.friction = 0.97;
    addParticle(p);
  }
  rings.add(new Ring(ix, iy, small.r, 4 + relV, 0.03, 2.5, dc));
  flash = max(flash, min(60, relV * 8));
  shake = max(shake, min(10, relV * 2));
  say("Kollision! Zwei Himmelskörper verschmelzen", #FFC8A0);
}

void swallow(BlackHole h, Body b) {
  b.dead = true;
  h.mass += b.mass * 0.5;
  h.updateRadius();
  h.pulse = 1;
  shake = max(shake, 6);
  color c = b.isStar() ? b.starColor() : b.c1;
  // Gezeitenkräfte zerreißen den Körper zu einer leuchtenden Scheibe
  for (int i = 0; i < 160; i++) {
    float a   = random(TWO_PI);
    float rad = h.r * random(2.5, 7);
    float vc  = sqrt(G * h.mass * rad / (rad * rad + 200)) * 0.9;
    Particle p = new Particle(h.x + cos(a) * rad, h.y + sin(a) * rad, sin(a) * vc, -cos(a) * vc, 1, c);
    addParticle(p);
  }
  rings.add(new Ring(h.x, h.y, h.r, 5, 0.025, 3, c));
  say(b.isStar() ? "Ein Stern wurde von einem Schwarzen Loch zerrissen!"
                 : "Ein Planet wurde vom Schwarzen Loch verschlungen", #FF9A70);
}

void emitCorona(Body b) {
  if (!b.isStar() || random(1) > 0.7) return;
  float a = random(TWO_PI), sp = random(1.5, 4);
  Particle p = new Particle(b.x + cos(a) * b.r, b.y + sin(a) * b.r,
                            b.vx + cos(a) * sp, b.vy + sin(a) * sp, 1, b.starColor());
  p.setLife((int) random(25, 60));
  p.big = false;
  addParticle(p);
}

void spawnBlackHole(float x, float y) {
  holes.add(new BlackHole(x, y, 2500, false));
  rings.add(new Ring(x, y, 260, -5, 0.02, 2, #B080FF));
  rings.add(new Ring(x, y, 160, -3.5, 0.02, 1.5, #FF9A60));
  shake = max(shake, 5);
  say("Ein Schwarzes Loch ist entstanden – nichts entkommt ihm", #C8A8FF);
}

void spawnGalaxy(float gx, float gy) {
  BlackHole core = new BlackHole(gx, gy, 1400, true);
  holes.add(core);
  int arms = (int) random(2, 5);
  float twist = random(3, 5);
  color armC = palette[(int) random(palette.length)];
  color coreC = #FFE0B0;
  float maxR = min(width, height) * 0.28;
  core.zone = maxR * 1.35;

  for (int i = 0; i < 2200; i++) {
    float t   = pow(random(1), 0.8);
    float rad = 25 + t * maxR;
    int arm   = i % arms;
    float a   = arm * TWO_PI / arms + t * twist + randomGaussian() * 0.22 * (1.2 - t);
    float vc  = GALAXY_SPIN * rad * (1 + 0.25 * (1 - rad / core.zone));
    color base = random(1) < 0.15 ? #FFFFFF : lerpColor(coreC, armC, t);
    Particle p = new Particle(gx + cos(a) * rad, gy + sin(a) * rad, sin(a) * vc, -cos(a) * vc,
                              0.12 + 0.5 * (1 - t) * (1 - t), base);
    p.cool = 1;   // Galaxie-Sterne leuchten dauerhaft
    p.big = random(1) < 0.1;
    addParticle(p);
  }
  rings.add(new Ring(gx, gy, 0, 10, 0.02, 2.5, armC));
  say("Eine Spiralgalaxie ist entstanden", #A8E8FF);
}

void gravityWave(float x, float y) {
  rings.add(new Ring(x, y, 0, 22, 0.025, 4, #B0C8FF));
  rings.add(new Ring(x, y, 0, 15, 0.022, 2, #FFFFFF));
  shake = max(shake, 6);
  float R = 450;
  for (Particle p : particles) {
    float dx = p.x - x, dy = p.y - y, d = sqrt(dx * dx + dy * dy);
    if (d < R && d > 1) {
      float imp = 9 * (1 - d / R);
      p.vx += dx / d * imp;
      p.vy += dy / d * imp;
      p.heat = max(p.heat, 0.6 * (1 - d / R));
    }
  }
  for (Body b : bodies) {
    float dx = b.x - x, dy = b.y - y, d = sqrt(dx * dx + dy * dy);
    if (d < R && d > 1) {
      float imp = 3.5 * (1 - d / R);
      b.vx += dx / d * imp;
      b.vy += dy / d * imp;
    }
  }
}

void say(String t, color c) {
  for (Message m : messages) if (m.text.equals(t)) { m.born = tick; return; }
  messages.add(new Message(t, c));
  if (messages.size() > 4) messages.remove(0);
}

// ================================================================
//   DARSTELLUNG
// ================================================================
void render() {
  if (trails && state == 2) {
    blendMode(BLEND);
    noStroke();
    fill(2, 2, 10, 38);
    rect(0, 0, width, height);
    // Restschleier entfernen (halbtransparentes Übermalen wird sonst nie ganz schwarz)
    blendMode(SUBTRACT);
    fill(4);
    rect(0, 0, width, height);
  } else {
    background(2, 2, 10);
  }

  pushMatrix();
  if (shake > 0.3 && !paused) translate(random(-shake, shake), random(-shake, shake));

  blendMode(ADD);
  if (state == 2) {
    if (tick % 4 == 0 || !nebulaReady) renderNebulaLayer();
    // im Spuren-Modus summiert sich der Hintergrund auf -> entsprechend schwächer zeichnen
    tint(trails ? 40 : 255);
    image(nebulaLayer, width / 2.0, height / 2.0, width, height);
    drawBgStars();
    // Feuerball des Urknalls
    float age = tick - universeStart;
    if (age < 120) {
      float t = age / 120.0;
      drawGlow(cx, cy, 200 + t * 1400, #FFD8B0, 255 * (1 - t) * (1 - t));
    }
  }

  drawParticles();
  for (BlackHole h : holes) drawHole(h);

  PVector light = new PVector();
  for (Body b : bodies) { lightDir(b, light); b.draw(light.x, light.y); }

  if (preview != null) {
    drawTrajectory();
    lightDir(preview, light);
    preview.draw(light.x, light.y);
    drawPreviewLabel();
  }

  blendMode(ADD);
  for (Ring r : rings) r.draw();
  if (state < 2) drawSingularity();
  popMatrix();

  if (flash > 1) {
    blendMode(ADD);
    noStroke();
    fill(255, 245, 230, flash);
    rect(0, 0, width, height);
  }

  blendMode(BLEND);
  drawHUD();
}

void renderNebulaLayer() {
  nebulaLayer.beginDraw();
  nebulaLayer.background(0);
  nebulaLayer.blendMode(ADD);
  nebulaLayer.imageMode(CENTER);
  nebulaLayer.noStroke();
  nebulaLayer.scale(1.0 / NEBULA_SCALE);
  for (Nebula n : nebulae) n.draw(nebulaLayer);
  nebulaLayer.endDraw();
  nebulaReady = true;
}

void drawParticles() {
  blendMode(ADD);
  // Leuchtspuren als schmale gefüllte Vierecke statt als Linien:
  // dicke Linien lässt Processing durch einen anfälligen Tessellator laufen (Absturzgefahr),
  // gefüllte Vierecke nie – und sie sehen identisch aus.
  noStroke();
  beginShape(QUADS);
  for (Particle p : particles) {
    float sp = sqrt(p.vx * p.vx + p.vy * p.vy);
    float len = min(sp * 1.6, 70);
    float ux = 1, uy = 0;
    if (sp > 0.0001) { ux = p.vx / sp; uy = p.vy / sp; }
    if (len < 0.9) len = 0.9;
    float hw = p.big ? 0.95 : 0.6;          // halbe Breite (entspricht Linienstärke 1,9 bzw. 1,2)
    float nx = -uy * hw, ny = ux * hw;
    float tx = p.x - ux * len, ty = p.y - uy * len;
    fill(p.col(), p.alpha());
    vertex(p.x + nx, p.y + ny);
    vertex(p.x - nx, p.y - ny);
    vertex(tx - nx, ty - ny);
    vertex(tx + nx, ty + ny);
  }
  endShape();
  // Glühende Funken: alle Glows in EINER Form (viel schneller als einzelne image()-Aufrufe)
  noStroke();
  beginShape(QUADS);
  texture(glow);
  for (Particle p : particles) {
    if (!p.big || p.heat <= 0.25) continue;
    int c = p.col();
    tint((c >> 16) & 255, (c >> 8) & 255, c & 255, 70 * p.heat);
    float h = (6 + p.heat * 26) * 0.5;
    vertex(p.x - h, p.y - h, 0, 0);
    vertex(p.x + h, p.y - h, 1, 0);
    vertex(p.x + h, p.y + h, 1, 1);
    vertex(p.x - h, p.y + h, 0, 1);
  }
  endShape();
}

void drawBgStars() {
  float fade = constrain((tick - universeStart - 30) / 180.0, 0, 1) * (trails ? 0.16 : 1);
  if (fade <= 0) return;
  for (int pass = 0; pass < 2; pass++) {
    strokeWeight(pass == 0 ? 1.4 : 2.6);
    beginShape(POINTS);
    for (BgStar s : bgStars) {
      if ((s.size > 2) != (pass == 1)) continue;
      stroke(s.c, s.b * (0.6 + 0.4 * sin(frameCount * s.sp + s.ph)) * fade);
      vertex(s.x, s.y);
    }
    endShape();
  }
}

void drawSingularity() {
  float age = tick - stateTick;
  float pulse = 1 + 0.15 * sin(frameCount * 0.06);
  float s = 60 * pulse, bright = 160, textA = min(255, age * 3);

  if (state == 1) {
    float t = constrain(age / 50.0, 0, 1);
    s = 60 + t * t * 300;
    bright = 160 + t * 95;
    textA = 255 * (1 - t);
    float rr = (1 - t) * min(width, height) * 0.6;
    if (rr > 2) ringShape(cx, cy, rr, 2, #FFDCB4, 200 * t);
  }

  drawGlow(cx, cy, s * 6,   #7864FF, bright * 0.35);
  drawGlow(cx, cy, s * 2.5, #FFC896, bright * 0.7);
  drawGlow(cx, cy, s,       #FFFFFF, bright);

  blendMode(BLEND);
  textAlign(CENTER, CENTER);
  textFont(fontTitle);
  fill(255, textA);
  text("U R K N A L L", cx, cy - 170);
  textFont(fontMid);
  fill(200, 210, 255, textA * (0.55 + 0.45 * sin(frameCount * 0.05)));
  text("Klicke irgendwo, um das Universum zu erschaffen", cx, cy + 160);
  blendMode(ADD);
}

void drawHole(BlackHole h) {
  float R = h.r * (1 + h.pulse * 0.35);
  blendMode(ADD);
  if (h.galactic) {
    drawGlow(h.x, h.y, R * 26, #FFD8A0, 70);
    drawGlow(h.x, h.y, R * 9,  #FFF0D8, 130);
  } else {
    drawGlow(h.x, h.y, R * 16, #7840FF, 55);
    drawGlow(h.x, h.y, R * 7,  #FF7828, 110 + h.pulse * 100);
  }
  // Akkretionsring
  for (int k = 0; k < 3; k++)
    ringShape(h.x, h.y, R * (1.3 + k * 0.25), 3 - k, color(255, 150 + k * 30, 80), 90 - k * 25);
  // rotierende Hotspots
  noStroke();
  for (int k = 0; k < 14; k++) {
    float a  = h.rot + k * TWO_PI / 14;
    float rr = R * (1.5 + 0.3 * sin(k * 1.7 + h.rot * 2));
    drawGlow(h.x + cos(a) * rr, h.y + sin(a) * rr, R * 1.4, #FFB070, 120);
  }
  // Photonenring
  ringShape(h.x, h.y, R * 1.125, 1.5, #FFEBD2, 210);
  // Ereignishorizont
  blendMode(BLEND);
  noStroke();
  fill(0);
  ellipse(h.x, h.y, R * 2, R * 2);
  blendMode(ADD);
}

void lightDir(Body b, PVector out) {
  Body best = null;
  float bd = 1e12;
  for (Body o : bodies) {
    if (o == b || !o.isStar()) continue;
    float d = sq(o.x - b.x) + sq(o.y - b.y);
    if (d < bd) { bd = d; best = o; }
  }
  if (best == null) out.set(-0.6, -0.6);
  else {
    out.set(best.x - b.x, best.y - b.y);
    out.normalize();
  }
}

void drawTrajectory() {
  float vx = (preview.x - mouseX) * LAUNCH, vy = (preview.y - mouseY) * LAUNCH;
  if (abs(vx) + abs(vy) < 0.05) return;
  blendMode(ADD);
  thickLine(preview.x, preview.y, mouseX, mouseY, 1, #FFFFFF, 70);
  noStroke();
  float px = preview.x, py = preview.y;
  for (int i = 0; i < 180; i++) {
    float ax = 0, ay = 0;
    boolean hit = false;
    for (Body b : bodies) {
      float dx = b.x - px, dy = b.y - py, d2 = dx * dx + dy * dy;
      if (d2 < sq(b.r + preview.r)) { hit = true; break; }
      float dd = d2 + 100, d = sqrt(dd);
      ax += dx / d * G * b.mass / dd;
      ay += dy / d * G * b.mass / dd;
    }
    for (BlackHole h : holes) {
      float dx = h.x - px, dy = h.y - py, d2 = dx * dx + dy * dy;
      float d = sqrt(d2) + 0.001;
      if (d < h.r + preview.r * 0.4) { hit = true; break; }
      float f = min(G * h.mass / (d2 + 400) * 0.6, 2.0);
      float reach = sq(h.r * 25);
      if (d2 > reach) f *= reach / d2;
      ax += dx / d * f;
      ay += dy / d * f;
    }
    if (hit) break;
    vx += ax; vy += ay;
    px += vx; py += vy;
    if (i % 3 == 0) {
      fill(170, 205, 255, 210 * (1 - i / 180.0));
      ellipse(px, py, 3.2, 3.2);
    }
  }
}

void drawPreviewLabel() {
  blendMode(BLEND);
  textAlign(CENTER, TOP);
  textFont(fontSmall);
  String label;
  if (preview.mass > SUPERNOVA_MASS * 0.8) label = "Stern – instabil!";
  else if (preview.isStar())              label = "Stern";
  else label = "Planet · Masse " + (int) preview.mass + "  (halten für einen Stern)";
  fill(220, 230, 255, 200);
  text(label, preview.x, preview.y + preview.r + 14);
}

void drawHUD() {
  if (state == 2) {
    int planets = 0, stars = 0;
    for (Body b : bodies) { if (b.isStar()) stars++; else planets++; }
    float age = (tick - universeStart) / 60.0 * 0.2;
    textFont(fontSmall);
    textAlign(LEFT, TOP);
    fill(200, 210, 255, 170);
    text("Alter des Universums: " + nf(age, 0, 1) + " Mrd. Jahre   ·   Teilchen: " + particles.size()
       + "   ·   Planeten: " + planets + "   ·   Sterne: " + stars
       + "   ·   Schwarze Löcher: " + holes.size() + (trails ? "   ·   Spuren an" : ""), 20, 18);

    if (showHelp) {
      float x0 = 24, lh = 22;
      float y0 = height - 24 - helpKeys.length * lh;
      noStroke();
      fill(8, 10, 28, 165);
      rect(x0 - 12, y0 - 12, 560, helpKeys.length * lh + 18, 10);
      for (int i = 0; i < helpKeys.length; i++) {
        fill(255, 215, 165);
        text(helpKeys[i], x0, y0 + i * lh);
        fill(210, 220, 255, 220);
        text(helpTexts[i], x0 + 170, y0 + i * lh);
      }
    } else {
      fill(200, 210, 255, 110);
      text("H = Hilfe", 20, height - 32);
    }

    if (paused) {
      textAlign(CENTER, CENTER);
      textFont(fontTitle);
      fill(255, 200);
      text("PAUSE", width / 2.0, height / 2.0);
    }
  }

  if (showFps) {
    textFont(fontSmall);
    textAlign(RIGHT, TOP);
    fill(frameRate > 45 ? #9CFFB0 : (frameRate > 25 ? #FFE08A : #FF8A8A));
    text((int) frameRate + " FPS", width - 20, 18);
  }

  textAlign(CENTER, CENTER);
  textFont(fontMid);
  for (int i = 0; i < messages.size(); i++) {
    Message m = messages.get(i);
    float age = tick - m.born;
    float a = 255 * min(1, age / 15.0) * constrain((260 - age) / 50.0, 0, 1);
    fill(m.c, a);
    text(m.text, width / 2.0, 64 + i * 30);
  }
}

// Ring als gefüllte Fläche: sieht aus wie eine dicke Linie, ist aber viel schneller
// (Linien ab Stärke 2 berechnet Processing sehr aufwendig)
void ringShape(float x, float y, float r, float w, color c, float a) {
  if (r < 1 || a <= 0) return;
  int seg = constrain((int) (r * 0.6), 32, 200);
  float r0 = max(0, r - w / 2), r1 = r + w / 2;
  noStroke();
  fill(c, a);
  beginShape(QUAD_STRIP);
  for (int i = 0; i <= seg; i++) {
    float an = TWO_PI * i / seg;
    float cs = cos(an), sn = sin(an);
    vertex(x + cs * r0, y + sn * r0);
    vertex(x + cs * r1, y + sn * r1);
  }
  endShape();
}

// dünne Linie als gefülltes Viereck (kein Linien-Tessellator nötig)
void thickLine(float x1, float y1, float x2, float y2, float w, color c, float a) {
  float dx = x2 - x1, dy = y2 - y1, d = sqrt(dx * dx + dy * dy);
  if (d < 0.5) return;
  float nx = -dy / d * w / 2, ny = dx / d * w / 2;
  noStroke();
  fill(c, a);
  beginShape(QUADS);
  vertex(x1 + nx, y1 + ny);
  vertex(x1 - nx, y1 - ny);
  vertex(x2 - nx, y2 - ny);
  vertex(x2 + nx, y2 + ny);
  endShape();
}

void drawGlow(float x, float y, float s, color c, float a) {
  tint((c >> 16) & 255, (c >> 8) & 255, c & 255, a);
  image(glow, x, y, s, s);
}

void drawGlow(PGraphics pg, float x, float y, float s, color c, float a) {
  pg.tint((c >> 16) & 255, (c >> 8) & 255, c & 255, a);
  pg.image(glow, x, y, s, s);
}

// schnelle Farbmischung (ersetzt lerpColor in der Teilchenschleife)
color mix(color a, color b, float t) {
  int ar = (a >> 16) & 255, ag = (a >> 8) & 255, ab = a & 255;
  int r  = ar + (int) ((((b >> 16) & 255) - ar) * t);
  int g  = ag + (int) ((((b >> 8) & 255) - ag) * t);
  int bl = ab + (int) (((b & 255) - ab) * t);
  return 0xFF000000 | (r << 16) | (g << 8) | bl;
}

PImage makeGlow(int s) {
  PImage img = createImage(s, s, ARGB);
  img.loadPixels();
  float r = s / 2.0;
  for (int y = 0; y < s; y++) {
    for (int x = 0; x < s; x++) {
      float d = dist(x, y, r, r) / r;
      float a = pow(constrain(1 - d, 0, 1), 2.2);
      img.pixels[y * s + x] = color(255, 255, 255, a * 255);
    }
  }
  img.updatePixels();
  return img;
}

// ================================================================
//   EINGABE
// ================================================================
void mousePressed() {
  if (state == 0) { state = 1; stateTick = tick; return; }
  if (state != 2) return;
  if (mouseButton == LEFT) {
    preview = new Body(mouseX, mouseY, 0, 0, 8);
    preview.isPreview = true;
  } else if (mouseButton == RIGHT) {
    spawnBlackHole(mouseX, mouseY);
  } else if (mouseButton == CENTER) {
    gravityWave(mouseX, mouseY);
  }
}

void mouseReleased() {
  if (preview != null) {
    preview.vx = (preview.x - mouseX) * LAUNCH;
    preview.vy = (preview.y - mouseY) * LAUNCH;
    preview.isPreview = false;
    bodies.add(preview);
    rings.add(new Ring(preview.x, preview.y, preview.r, 3, 0.04, 1.5, preview.c1));
    if (!preview.isStar() && bodies.size() == 1)
      say("Ein Planet ist geboren – er sammelt Sternenstaub und wächst", #C8E0FF);
    preview = null;
  }
}

void keyPressed() {
  char k = Character.toLowerCase(key);
  if (k == 'r') { resetUniverse(); return; }
  if (k == 'h') showHelp = !showHelp;
  if (k == 'f') showFps = !showFps;
  if (state != 2) return;
  if (k == 't') trails = !trails;
  if (k == 'p') paused = !paused;
  if (k == 'g') spawnGalaxy(mouseX, mouseY);
  if (k == 'w') gravityWave(mouseX, mouseY);
  if (k == 'c') { bodies.clear(); holes.clear(); say("Alle Himmelskörper entfernt", #C8D0FF); }
  if (k == 's') { saveFrame("urknall-####.png"); say("Screenshot gespeichert", #C8D0FF); }
}

// ================================================================
//   KLASSEN
// ================================================================
class Particle {
  float x, y, vx, vy, heat, cool, friction = 1, flicker;
  int life = -1, maxLife = 1;
  color base;
  boolean big, dead;

  Particle(float x, float y, float vx, float vy, float heat, color base) {
    this.x = x; this.y = y; this.vx = vx; this.vy = vy;
    this.heat = heat; this.base = base;
    cool = random(0.975, 0.99);
    flicker = random(TWO_PI);
    big = random(1) < 0.12;
  }

  void setLife(int frames) { life = frames; maxLife = frames; }

  // heiß = weiß -> orange -> abgekühlt = Grundfarbe
  color col() {
    if (heat > 0.5) return mix(HOT, WHITE, min(1, (heat - 0.5) * 2));
    return mix(base, HOT, heat * 2);
  }

  float alpha() {
    float a = 80 + 175 * heat;
    a *= 0.85 + 0.15 * sin(frameCount * 0.15 + flicker);
    if (life > 0) a *= life / (float) maxLife;
    return a;
  }
}

class Body {
  float x, y, vx, vy, mass, r, tilt, spin, ringScale;
  color c1, c2;
  boolean ringed, wasStar = false, dead = false, isPreview = false;

  Body(float x, float y, float vx, float vy, float m) {
    this.x = x; this.y = y; this.vx = vx; this.vy = vy; this.mass = m;
    int t = (int) random(PL_LIGHT.length);
    c1 = PL_LIGHT[t];
    c2 = PL_DARK[t];
    ringed = random(1) < 0.35;
    tilt = random(-0.6, 0.6);
    spin = random(TWO_PI);
    ringScale = random(1.7, 2.3);
    updateRadius();
  }

  void updateRadius() { r = 4 + sqrt(mass) * 1.1; }
  boolean isStar() { return mass >= STAR_MASS; }

  void grow(float amount) {
    mass += amount;
    if (isPreview) mass = min(mass, SUPERNOVA_MASS * 0.9);
    updateRadius();
    if (isStar() && !wasStar) { wasStar = true; ignite(this); }
  }

  color starColor() {
    float t = constrain(map(mass, STAR_MASS, SUPERNOVA_MASS, 0, 1), 0, 1);
    if (t < 0.5) return lerpColor(#FFA860, #FFF0D0, t * 2);
    return lerpColor(#FFF0D0, #A8C8FF, (t - 0.5) * 2);
  }

  void draw(float lx, float ly) {
    if (isStar()) drawStar();
    else drawPlanet(lx, ly);
  }

  void drawStar() {
    float inst  = constrain(map(mass, SUPERNOVA_MASS * 0.8, SUPERNOVA_MASS, 0, 1), 0, 1);
    float pulse = 1 + (0.05 + inst * 0.25) * sin(frameCount * (0.08 + inst * 0.5) + spin);
    color sc = lerpColor(starColor(), #FF5060, inst * 0.5);
    blendMode(ADD);
    drawGlow(x, y, r * 14 * pulse, sc, 60);
    drawGlow(x, y, r * 6 * pulse, sc, 140);
    drawGlow(x, y, r * 3, #FFFFFF, 200);
    // Lichtkreuz
    float L = r * 7 * pulse;
    thickLine(x - L, y, x + L, y, 1.5, sc, 70);
    thickLine(x, y - L, x, y + L, 1.5, sc, 70);
    noStroke();
    fill(255);
    ellipse(x, y, r * 1.6, r * 1.6);
  }

  void drawPlanet(float lx, float ly) {
    blendMode(ADD);
    drawGlow(x, y, r * 5, c1, 55);
    if (ringed && r > 9) drawRing(false);

    blendMode(BLEND);
    noStroke();
    int steps = 12;
    for (int k = 0; k < steps; k++) {
      float t = k / (float) (steps - 1);
      fill(lerpColor(c2, c1, t));
      float rr = r * (1 - t * 0.8);
      ellipse(x + lx * r * t * 0.45, y + ly * r * t * 0.45, rr * 2, rr * 2);
    }

    blendMode(ADD);
    drawGlow(x + lx * r * 0.45, y + ly * r * 0.45, r * 1.2, #FFFFFF, 60);
    ringShape(x, y, r + 1, 1.5, c1, 70);
    if (ringed && r > 9) drawRing(true);
  }

  void drawRing(boolean front) {
    pushMatrix();
    translate(x, y);
    rotate(tilt);
    noStroke();
    float rx = r * ringScale, ry = rx * 0.28;
    color rc = lerpColor(c1, #FFFFFF, 0.3);
    for (int k = 0; k < 3; k++) {
      float s = 1 + k * 0.12, hw = (2.2 - k * 0.6) / 2;
      fill(rc, 120 - k * 35);
      float a0 = front ? 0 : PI;
      beginShape(QUAD_STRIP);
      for (int i = 0; i <= 40; i++) {
        float an = a0 + PI * i / 40.0;
        float cs = cos(an), sn = sin(an);
        vertex(cs * (rx * s - hw), sn * (ry * s - hw * 0.28));
        vertex(cs * (rx * s + hw), sn * (ry * s + hw * 0.28));
      }
      endShape();
    }
    popMatrix();
  }
}

class BlackHole {
  float x, y, mass, r, rot, pulse, zone = 0;
  boolean galactic;

  BlackHole(float x, float y, float m, boolean galactic) {
    this.x = x; this.y = y; this.mass = m; this.galactic = galactic;
    rot = random(TWO_PI);
    updateRadius();
  }

  void updateRadius() { r = (galactic ? 6 : 8) + sqrt(mass) * 0.2; }
}

class Ring {
  float x, y, r, v, decay, w, life = 1;
  color c;

  Ring(float x, float y, float r0, float v, float decay, float w, color c) {
    this.x = x; this.y = y; this.r = r0; this.v = v;
    this.decay = decay; this.w = w; this.c = c;
  }

  void update() {
    r += v;
    if (v > 0) v *= 0.99;
    if (r <= 0) { r = 0; life = 0; }
    life -= decay;
  }

  void draw() {
    if (r < 2 || life <= 0) return;   // winzige Ellipsen bringen P2D zum Absturz
    ringShape(x, y, r, w * life + 0.5, c, 255 * life * life);
  }
}

class Nebula {
  float x, y, s, vx, vy, a = 0, target, ph;
  color c1, c2;

  Nebula(float x, float y, float s, float target) {
    this.x = x; this.y = y; this.s = s; this.target = target;
    c1 = palette[(int) random(palette.length)];
    c2 = palette[(int) random(palette.length)];
    vx = random(-0.06, 0.06);
    vy = random(-0.06, 0.06);
    ph = random(TWO_PI);
  }

  void update() {
    x += vx;
    y += vy;
    a += (target - a) * 0.008;
  }

  void draw(PGraphics pg) {
    float w = 1 + 0.06 * sin(frameCount * 0.01 + ph);
    drawGlow(pg, x, y, s * w, c1, a);
    drawGlow(pg, x + s * 0.18 * cos(ph), y + s * 0.14 * sin(ph), s * 0.65 * w, c2, a * 0.9);
    drawGlow(pg, x - s * 0.15 * sin(ph), y + s * 0.1, s * 0.35, #FFFFFF, a * 0.35);
  }
}

class BgStar {
  float x, y, b, ph, sp, size;
  color c;

  BgStar() {
    x = random(width);
    y = random(height);
    b = random(60, 220);
    ph = random(TWO_PI);
    sp = random(0.02, 0.08);
    size = random(1) < 0.9 ? random(1, 1.8) : random(2, 3);
    c = random(1) < 0.7 ? #FFFFFF : palette[(int) random(palette.length)];
  }
}

class Message {
  String text;
  color c;
  int born;

  Message(String text, color c) {
    this.text = text;
    this.c = c;
    this.born = tick;
  }
}
