// Append to a test progs.src and call MVR_RunMagPushTests from StartFrame.
float mag_push_ran;
void() MVR_RunMagPushTests =
{
    if (mag_push_ran) return;
    mag_push_ran = TRUE;
    entity saved = self;
    float dt = frametime;
    frametime = 0.014;
    self = spawn();
    self.classname = "player";
    self.health = 100;
    self.vrbits0 = MVR_TRACKED | 2 | 4;
    self.weapon = IT_NAILGUN;
    entity gun = spawn();
    self.nail_main = gun;
    gun.spiker = gun.nail_loaded = gun.nail_ready = TRUE;
    gun.nail_rounds = 12;
    entity mag = spawn();
    mag.spiker = TRUE;
    mag.nail_rounds = 20;
    setmodel(mag,"progs/spikermag.mdl");
    self.offhandpos = '5.5 5 -1';
    MVR_HoldNailMag(mag,gun,self.offhandpos);
    MVR_NailHand(FALSE);
    self.offhandpos_y = 1.1;
    MVR_NailHand(FALSE);
    if (!mag.mag_touching || mag.origin_y <= self.offhandpos_y || !gun.nail_loaded)
        error("light contact should resist, not eject");
    self.offhandpos_x += 0.2;
    MVR_NailHand(FALSE);
    if (!gun.nail_loaded) error("tangential slide");
    self.button3 = TRUE;
    self.offhandpos_y = 0.65;
    MVR_NailHand(FALSE);
    entity spent = find(world,classname,"mvr_loose_nailmag");
    if (!spent || spent.velocity_y >= 0 || spent.nail_rounds != 11 || gun.nail_loaded ||
        gun.nail_rounds != 1 || !gun.nail_ready || self.nail_mag != mag) error("Spiker dislodge");
    self.button3 = FALSE;
    MVR_NailHand(FALSE);
    if (self.nail_mag != mag || gun.nail_loaded || find(spent,classname,"mvr_loose_nailmag"))
        error("duplicate drop or snap-in");
    self.offhandpos_z = -3;
    MVR_NailHand(FALSE);
    self.offhandpos_z = -1;
    MVR_NailHand(FALSE);
    if (self.nail_mag || !gun.nail_loaded || gun.nail_rounds != 21) error("Spiker reseat");
    remove(spent);

    // Neither a near miss nor a tracking jump into overlap should eject.
    gun.nail_ready = gun.nail_rounds = 0;
    mag = spawn();
    mag.spiker = TRUE;
    mag.nail_rounds = 10;
    setmodel(mag,"progs/spikermag.mdl");
    self.offhandpos = '5 4 -9';
    MVR_HoldNailMag(mag,gun,self.offhandpos);
    MVR_NailHand(FALSE);
    self.offhandpos_y = -4;
    MVR_NailHand(FALSE);
    if (!gun.nail_loaded || mag.mag_touching) error("near miss");
    self.offhandpos = '5 25 -1';
    MVR_NailHand(FALSE);
    self.offhandpos_y = 0.4;
    MVR_NailHand(FALSE);
    MVR_NailHand(FALSE);
    if (!gun.nail_loaded) error("tracking jump");
    self.offhandpos_y = 4;
    MVR_NailHand(FALSE);
    self.offhandpos_y = -4;
    MVR_NailHand(FALSE);
    spent = find(world,classname,"mvr_loose_nailmag");
    if (!spent || spent.nail_rounds || gun.nail_loaded || self.nail_mag != mag)
        error("empty magazine");
    remove(spent);
    remove(mag);
    self.nail_mag = world;
    gun.nail_loaded = gun.nail_ready = TRUE;

    // Same rolled off-hand swipe with both variants of IT_NAILGUN.
    self.nail_main = world;
    self.nail_off = gun;
    self.weapon = IT_NO_WEAPON;
    self.weapon2 = IT_NAILGUN;
    self.vrbits0 = MVR_TRACKED | 8 | 16;
    self.offhandpos = '0 0 0';
    self.handrot = self.offhandrot = self.offshotrot = '0 0 90';
    gun.nail_rounds = 7;
    self.handpos = '5.5 1 4';
    mag = spawn();
    mag.spiker = TRUE;
    mag.nail_rounds = 13;
    setmodel(mag,"progs/spikermag.mdl");
    MVR_HoldNailMag(mag,gun,self.handpos);
    MVR_NailHand(TRUE);
    self.handpos_z = -4;
    MVR_NailHand(TRUE);
    spent = find(world,classname,"mvr_loose_nailmag");
    if (!spent || spent.velocity_z >= 0 || spent.nail_rounds != 6 || gun.nail_loaded ||
        gun.nail_rounds != 1 || self.nail_mag != mag) error("rolled Spiker sweep");
    remove(spent);
    remove(mag);
    self.nail_mag = world;

    gun.spiker = FALSE;
    gun.nail_loaded = gun.nail_ready = TRUE;
    gun.nail_rounds = 7;
    self.handpos = '8 2 4';
    mag = spawn();
    mag.nail_rounds = 13;
    setmodel(mag,"progs/mvr_nailmag.mdl");
    MVR_HoldNailMag(mag,gun,self.handpos);
    MVR_NailHand(TRUE);
    self.handpos_z = -4;
    MVR_NailHand(TRUE);
    if (!gun.nail_loaded || gun.nail_rounds != 7 || self.nail_mag != mag ||
        find(world,classname,"mvr_loose_nailmag")) error("nailgun push must do nothing");
    self.handpos_z = -7;
    self.vrbits0 |= 524288;
    MVR_NailHand(TRUE);
    spent = find(world,classname,"mvr_loose_nailmag");
    if (!spent || spent.nail_rounds != 7 || gun.nail_loaded) error("nailgun button eject");
    self.handpos_z = 0;
    MVR_NailHand(TRUE);
    if (!gun.nail_loaded || self.nail_mag || gun.nail_rounds != 13) error("nailgun reseat");
    remove(spent);
    remove(gun);
    self.nail_off = world;
    self.weapon = IT_SHOTGUN;
    self.weapon2 = 0;
    self.vrbits0 = MVR_TRACKED | 2 | 4;
    self.handrot = self.offhandrot = self.handpos = '0 0 0';
    self.pistol_ammo_count = 6;
    mag = spawn();
    mag.count = 8;
    setmodel(mag,"progs/pistol_mag.mdl");
    self.offhandpos = '0 3 -3';
    MVR_HoldPistolMag(mag,FALSE);
    MVR_PistolHand(FALSE,self,TRUE);
    self.offhandpos_y = 0.5;
    MVR_PistolHand(FALSE,self,TRUE);
    if (self.mvr_pistol_phase == MVR_NO_MAG || self.pistol_ammo_count != 6 ||
        self.mvr_mag != mag || find(world,classname,"mvr_loose_pistolmag"))
        error("pistol push must do nothing");
    self.vrbits0 |= 1048576;
    MVR_PistolHand(FALSE,self,TRUE);
    spent = find(world,classname,"mvr_loose_pistolmag");
    if (!spent || spent.count != 5 || self.pistol_ammo_count != 1 || self.mvr_mag != mag ||
        self.mvr_pistol_phase != MVR_NO_MAG) error("pistol button eject");
    self.vrbits0 &~= 1048576;
    self.offhandpos_z = -1;
    MVR_PistolHand(FALSE,self,TRUE);
    if (self.mvr_mag || self.pistol_ammo_count != 9) error("pistol reseat");
    remove(spent);

    for (float k=0; k<2; k++) {
        float id = WID_TRENCH+k;
        self.weapon = id;
        self.knight_ready[k] = 1;
        self.knight_loaded[k] = 5;
        vector well = k ? '4.78 0 0.91' : '4.2 0 1.96';
        self.offhandpos = well+'0 3 0';
        mag = KnightNewMag(id,7);
        KnightHoldMag(mag,TRUE,FALSE);
        KnightHand(FALSE,id,FALSE,FALSE,FALSE);
        self.offhandpos_y = 0.4;
        KnightMagHand(TRUE);
        KnightHand(FALSE,id,FALSE,FALSE,FALSE);
        if (self.knight_ready[k] != 1 || self.knight_loaded[k] != 5 || self.knight_mag[1] != mag)
            error("Trench weapon push must do nothing");
        KnightHand(FALSE,id,FALSE,FALSE,TRUE);
        spent = find(world,classname,"mvr_knight_mag");
        if (spent == mag) spent = find(mag,classname,"mvr_knight_mag");
        if (!spent || spent.count != 4 || self.knight_loaded[k] != 1 ||
            self.knight_mag[1] != mag || !(self.knight_ready[k] & 4)) error("Trench button eject");
        self.offhandpos = well-'0 0 2';
        KnightMagHand(TRUE);
        KnightHand(FALSE,id,FALSE,FALSE,FALSE);
        self.offhandpos = well;
        KnightMagHand(TRUE);
        KnightHand(FALSE,id,FALSE,FALSE,FALSE);
        if (self.knight_mag[1] || self.knight_loaded[k] != 8 || self.knight_ready[k] != 1)
            error("Trench reseat");
        remove(spent);
    }
    remove(self);
    self = saved;
    frametime = dt;
    localcmd("echo MAG_PUSH_PASS\nquit\n");
}
