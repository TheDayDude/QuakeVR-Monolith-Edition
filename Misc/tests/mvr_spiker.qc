// Append to a test progs.src and call MVR_RunSpikerTests from StartFrame.
float spiker_test_ran;
entity spiker_test_nail;
float spiker_test_impact_speed;
void() SpikerTestImpact = { spiker_test_impact_speed = vlen(self.velocity); }
void() MVR_RunSpikerTests =
{
    if (spiker_test_ran) {
        if (spiker_test_ran == 1) {
            float speed = spiker_test_impact_speed ? spiker_test_impact_speed : vlen(spiker_test_nail.velocity);
            if (fabs(speed - 2800) > 0.01) error("engine clipped Spiker velocity");
            spiker_test_ran = 2;
            localcmd("echo SPIKER_FIRE_PASS\nquit\n");
        }
        return;
    }
    spiker_test_ran = TRUE;
    entity saved = self;
    float saved_dt = frametime;
    frametime = 0.014;
    self = spawn();
    self.classname = "player";
    self.health = 100;
    self.vrbits0 = MVR_TRACKED;
    self.weapon = IT_NAILGUN;
    self.nail_main = spawn();
    entity g = self.nail_main;
    MVR_SpawnSpiker(g, '0 0 0');
    self.offhandpos = '5 -5 4';
    self.button3 = self.button0 = TRUE;
    MVR_NailFrame();
    if (g.nail_pull || find(world,classname,"nail")) error("safety");
    self.vrbits0 |= 1048576;
    MVR_NailFrame();
    if (!g.nail_pull || g.nail_ready || !g.nail_loaded) error("bolt acquisition");
    self.offhandpos_x -= 3;
    MVR_NailFrame();
    if (!g.nail_full) error("bolt stroke");
    self.button0 = self.button3 = FALSE;
    MVR_NailFrame();
    if (!g.nail_ready) error("chamber");
    self.muzzlepos = '-367 189 61';
    self.button0 = TRUE;
    MVR_NailFrame();
    entity projectile = find(world,classname,"nail");
    if (!projectile || projectile.dmg != 24 || g.nail_rounds != 29) error("projectile");
    if (projectile.origin != self.muzzlepos || projectile.velocity != '2800 0 0' ||
        projectile.scale != 0.125 || fabs(g.nail_nextshot-time-0.14) > 0.001) error("shot parameters");
    MVR_NailFrame();
    if (g.nail_rounds != 29) error("cooldown");
    self.button0 = FALSE;
    self.offhandpos = '5.5 0 -1';
    self.button3 = TRUE;
    MVR_NailFrame();
    if (!g.spiker_mag_grab || !g.nail_loaded || self.nail_mag || g.nail_pull) error("seated grab");
    self.offhandpos_y += 3;
    MVR_NailFrame();
    if (!g.nail_loaded) error("sideways tug");
    for (float drift = 0; drift < 40; drift++) {
        self.offhandpos_z -= 0.1;
        MVR_NailFrame();
    }
    if (!g.nail_loaded) error("slow drift");
    self.offhandpos_z = -1;
    g.spiker_mag_time = time - 0.4;
    self.button3 = FALSE;
    MVR_NailFrame();
    if (!g.nail_loaded || g.spiker_mag_grab) error("cancel hold");
    self.button3 = TRUE;
    self.offhandpos_y = 0;
    MVR_NailFrame();
    self.offhandpos_z -= 2;
    self.offhandvel_z = -32;
    MVR_NailFrame();
    entity mag = self.nail_mag;
    if (!mag || mag.nail_rounds != 28 || !g.nail_ready || g.nail_rounds != 1 || g.nail_loaded)
        error("retained magazine and chamber");
    self.offhandrot_y = 90;
    MVR_NailFrame();
    if (self.nail_mag != mag || !mag.spiker_clear_well || mag.mvr_held_ammo_spin == '0 0 0')
        error("rotation and reinsertion lockout");
    self.offhandpos_z = -1;
    MVR_NailFrame();
    if (self.nail_mag || !g.nail_loaded || g.nail_rounds != 29) error("reinsertion");
    self.button3 = FALSE;
    MVR_NailFrame();
    self.button3 = TRUE;
    MVR_NailFrame();
    self.button3 = FALSE;
    MVR_NailFrame();
    mag = find(world, classname, "mvr_loose_nailmag");
    if (self.nail_mag || g.nail_loaded || !mag || mag.nail_rounds != 28) error("tap drop");

    self.weapon = IT_NO_WEAPON;
    self.weapon2 = IT_NAILGUN;
    self.nail_main = world;
    self.nail_off = g;
    g.nail_loaded = TRUE;
    g.nail_rounds = 1;
    self.offhandpos = '0 0 0';
    self.handpos = '5.5 1 0';
    self.offshotrot = '0 0 90';
    self.button0 = TRUE;
    MVR_NailFrame();
    self.handpos_y += 5;
    MVR_NailFrame();
    if (!self.nail_mag || self.nail_mag.nail_rounds || g.nail_loaded || !g.nail_ready)
        error("rolled left-handed empty magazine");
    self.button0 = FALSE;
    MVR_NailFrame();
    if (self.nail_mag) error("trigger release");
    // Measure the velocity after engine physics or at the first impact.
    spiker_test_nail = projectile;
    projectile.touch = SpikerTestImpact;
    W_FireTwinNailgun(0);
    entity standard = find(projectile, classname, "nail");
    if (!standard || standard.scale || standard.mvr_projectile_speed || standard.velocity != '1996 0 0')
        error("ordinary nailgun changed");
    remove(standard);
    frametime = saved_dt;
    self = saved;
}
