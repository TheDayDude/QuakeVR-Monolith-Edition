float pistol_test_ran, pistol_test_checks;
void(float ok, string message) PistolAssert =
{
    pistol_test_checks += 1;
    if (!ok) error(message);
}
void(entity mag, float off) PistolTestForceCatchMag =
{
    vector palm = '-396 194 72';
    setorigin(mag, palm + '100 0 0' - (MVR_PullCenter(mag) - mag.origin));
    self.vrbits0 = MVR_TRACKED;
    self.button0 = self.button3 = FALSE;
    if (off) {
        self.offhandpos = palm;
        self.offhandrot = '0 0 0';
        self.offhandvel = '-10 0 10';
    } else {
        self.handpos = palm;
        self.handrot = '0 0 0';
        self.handvel = '-10 0 10';
    }
    MVR_ForceHand(off);
    PistolAssert((off ? self.offhand_fgtarget : self.mainhand_fgtarget) == mag, "loose magazine can be targeted");
    if (off) self.button3 = TRUE;
    else self.button0 = TRUE;
    MVR_ForceHand(off);
    PistolAssert(mag.fg_state == 1 && !mag.vr_rigid, "magazine flick starts flight");
    mag.mvr_fg_elapsed = mag.mvr_fg_duration - frametime;
    if (off) self.offhandpos = MVR_PullCenter(mag);
    else self.handpos = MVR_PullCenter(mag);
    self.vrbits0 |= off ? 2 : 8;
    MVR_ForceHand(off);
    PistolAssert(!mag.fg_state && mag.solid == SOLID_NOT && !mag.nextthink, "catch clears flight and despawn");
}

void() MVR_RunPistolTests =
{
    if (pistol_test_ran) return;
    pistol_test_ran = TRUE;
    entity saved = self;
    entity player = spawn();
    self = player;
    self.classname = "player";
    self.health = 100;
    self.animcontroller = spawn();
    self.animcontroller.owner = self;
    self.vrbits0 = MVR_TRACKED;
    self.weapon = IT_NO_WEAPON;
    self.handpos = '-396 194 72';
    self.handrot = '0 0 0';
    self.movetype = MOVETYPE_WALK;
    cvar_set("mvr_limited_pistol_ammo", "1");
    self.weapon = IT_SHOTGUN;
    self.pistol_ammo_count = 10;
    MVR_PistolFrame();
    PistolAssert(self.mvr_pistol_reserve == 90, "starting pistol and reserve total 100");
    self.mvr_pistol_reserve = 3;
    self.offhand_hotspot = 12;
    self.vrbits0 |= 2;
    MVR_PistolHand(FALSE, self, TRUE);
    PistolAssert(self.mvr_mag && self.mvr_mag.count == 3 && !self.mvr_pistol_reserve, "last pouch magazine is partial");
    MVR_SaveHolsterParms();
    PistolAssert(parm54 == 3 && parm55 == 1, "held rounds and starter grant survive map change");
    remove(self.mvr_mag);
    self.mvr_mag = world;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_mag && !self.mvr_pistol_reserve, "empty reserve stays empty");

    entity soldier = spawn();
    self = soldier;
    pistolarmy_die();
    entity dropped = find(world, classname, "mvr_loose_weapon");
    PistolAssert(dropped && dropped.mvr_pistol_phase == MVR_NEEDS_SLIDE &&
        dropped.mvr_seated_rounds >= 1 && dropped.mvr_seated_rounds <= 10, "trenchknight pistol load");
    remove(dropped);
    float magazine_count = 0;
    entity loot;
    while ((loot = find(world, classname, "mvr_loose_pistolmag"))) {
        PistolAssert(loot.count == 10, "full spare magazine");
        magazine_count++;
        remove(loot);
    }
    PistolAssert(magazine_count >= 1 && magazine_count <= 3, "trenchknight spare magazine count");
    remove(soldier);
    self = player;
    cvar_set("mvr_limited_pistol_ammo", "0");
    MVR_PistolHand(FALSE, self, TRUE);
    PistolAssert(self.mvr_mag && self.mvr_mag.count == 10, "unlimited pouch default");
    remove(self.mvr_mag);
    self.mvr_mag = world;
    self.weapon = IT_NO_WEAPON;
    self.offhand_hotspot = 0;
    self.vrbits0 = MVR_TRACKED;
    entity pickup = spawn();
    self = pickup;
    SetupPistolPickup();
    self.touch = weapon_touch;
    self.flags = FL_ITEM;
    self.solid = SOLID_TRIGGER;
    setsize(self, '-8 -8 -8', '8 8 8');
    setorigin(self, '-296 194 72');
    self = player;
    cvar_set("vr_forcegrab_mode", "1");
    cvar_set("vr_forcegrab_distance", "500");
    cvar_set("vr_forcegrab_cone", "35");
    cvar_set("vr_forcegrab_flick_speed", "0.1");
    MVR_ForceHand(FALSE);
    PistolAssert(self.mainhand_fgtarget == pickup, "map pistol can be targeted");
    self.button0 = TRUE;
    self.handvel = '-10 0 10';
    MVR_ForceHand(FALSE);
    PistolAssert(self.mainhand_fgpulled == pickup, "flick starts pistol flight");
    pickup.mvr_fg_elapsed = pickup.mvr_fg_duration - frametime;
    self.handpos = MVR_PullCenter(pickup);
    self.vrbits0 |= 8;
    MVR_ForceHand(FALSE);
    PistolAssert(self.weapon == IT_SHOTGUN && self.pistol_ammo_count == 10, "force catch equips loaded pistol");
    PistolAssert(!self.mainhand_fgpulled, "catch clears flight");

    self.vrbits0 = MVR_TRACKED | 2;
    self.offhand_hotspot = 12;
    self.offhandpos = self.handpos + '0 30 -10';
    self.offhandrot = '20 35 45';
    MVR_PistolFrame();
    entity magazine = self.mvr_mag;
    PistolAssert(magazine && magazine.count == 10, "pouch supplies full magazine");
    PistolAssert(magazine.angles == '-20 35 45', "pouch magazine follows initial wrist rotation");
    self.offhandrot = '-25 90 70';
    self.vrbits0 |= 4;
    float saved_frametime = frametime;
    frametime = 0.02;
    MVR_PistolFrame();
    frametime = saved_frametime;
    PistolAssert(magazine.origin == self.offhandpos && magazine.angles != '25 90 70' &&
        vlen(magazine.mvr_held_ammo_spin) > 0, "held magazine stays in the palm and turns with angular inertia");
    self.offhand_hotspot = 0;
    self.offhandvel = '20 30 40';
    self.offhandavel = '1 2 3';
    self.vrbits0 = MVR_TRACKED;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_mag && magazine.vr_rigid && magazine.velocity == '20 30 40', "released magazine becomes moving rigid body");
    PistolAssert(magazine.vr_spin == '1 2 3', "released magazine inherits angular velocity");
    self.vrbits0 |= 2;
    MVR_PistolFrame();
    PistolAssert(self.mvr_mag == magazine && !magazine.vr_rigid, "dropped magazine can be grabbed again");
    self.mvr_pistol_phase = MVR_NO_MAG;
    self.pistol_ammo_count = 0;
    self.offhandpos = self.handpos;
    self.vrbits0 |= 4;
    magazine.wait = 0;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_mag && self.mvr_pistol_phase == MVR_NEEDS_SLIDE && self.mvr_seated_rounds == 10, "magazine still inserts and requires slide");
    self.vrbits0 = MVR_TRACKED;
    self.offhandpos = self.handpos + '0 0 2';
    self.button3 = TRUE;
    MVR_PistolFrame();
    self.offhandpos_x -= 2;
    MVR_PistolFrame();
    self.button3 = FALSE;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_pistol_phase && self.pistol_ammo_count == 10, "rack still completes reload");
    self.handavel = '3 2 1';
    self.offhandpos = self.handpos + '0 30 0';
    self.vrbits0 = MVR_TRACKED | 1048576;
    MVR_PistolFrame();
    entity ejected = find(world, classname, "mvr_loose_pistolmag");
    PistolAssert(ejected && ejected.vr_rigid && ejected.count == 9, "ejected magazine keeps rounds and uses rigid physics");
    PistolAssert(ejected.vr_spin == '3 2 1' && self.mvr_pistol_phase == MVR_NO_MAG && self.pistol_ammo_count == 1, "eject inherits wrist spin and leaves one chambered round");
    // Equip a second pistol by reaching for a map pickup with the left hand.
    pickup = spawn();
    self = pickup;
    SetupPistolPickup();
    self.touch = weapon_touch;
    self.flags = FL_ITEM;
    self.solid = SOLID_TRIGGER;
    setsize(self, '-8 -8 -8', '8 8 8');
    setorigin(self, '-296 194 72');
    self = player;
    self.offhandpos = modelcentre(pickup);
    self.offhandrot = '0 0 0';
    self.vrbits0 = MVR_TRACKED | 2;
    self.button0 = self.button3 = FALSE;
    MVR_PistolFrame();
    entity left = self.mvr_offweapon;
    PistolAssert(left && self.weapon2 == IT_SHOTGUN && left.pistol_ammo_count == 10,
        "left hand can pick up a loaded map pistol with the right pistol still equipped");
    self.offmuzzlepos = self.offhandpos;
    self.offshotrot = '0 0 0';
    self.button3 = TRUE;
    W_WeaponFrame();
    PistolAssert(left.pistol_ammo_count == 9 && self.pistol_ammo_count == 1 && self.weaponframe2 == 11,
        "left trigger fires only the left pistol");
    W_WeaponFrame();
    PistolAssert(left.pistol_ammo_count == 9, "holding the left trigger does not fire again");
    self.button3 = FALSE;
    W_WeaponFrame();

    self.vrbits0 = MVR_TRACKED | 524288;
    MVR_PistolFrame();
    PistolAssert(left.mvr_pistol_phase == MVR_NO_MAG && left.pistol_ammo_count == 1,
        "left eject keeps the chambered round");
    self.weapon = IT_NO_WEAPON;
    self.vrbits0 = MVR_TRACKED;
    self.handpos = self.offhandpos + '0 0 2';
    self.button0 = TRUE;
    MVR_PistolFrame();
    self.handpos_x -= 0.5;
    MVR_PistolFrame();
    PistolAssert(left.pistol_ammo_count == 1 && !find(world, classname, "mvr_live_pistol"),
        "partial slide pull leaves the live chamber alone");
    self.handpos_x -= 2;
    MVR_PistolFrame();
    entity round = find(world, classname, "mvr_live_pistol");
    PistolAssert(round && round.movetype == MOVETYPE_BOUNCE && !left.pistol_ammo_count,
        "full slide pull ejects a live round without the magazine");
    MVR_PistolFrame();
    PistolAssert(!find(round, classname, "mvr_live_pistol"), "holding the slide back ejects only once");
    self.button0 = FALSE;
    MVR_PistolFrame();
    self.handpos = round.origin;
    self.vrbits0 |= 8;
    MVR_PistolFrame();
    PistolAssert(self.mvr_pistol_round[0] == round && round.solid == SOLID_NOT, "loose pistol round grabs by hand");
    self.handpos = self.offhandpos + '2.6 0 4';
    self.vrbits0 = MVR_TRACKED;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_pistol_round[0] && left.pistol_ammo_count == 1, "round can be returned to the empty chamber");
    self.handpos = self.offhandpos + '0 0 2';
    self.button0 = TRUE;
    MVR_PistolFrame();
    self.handpos_x -= 2;
    MVR_PistolFrame();
    round = find(world, classname, "mvr_live_pistol");
    self.button0 = FALSE;
    MVR_PistolFrame();
    left.mvr_slide_travel = 0;

    setorigin(round, '-296 194 72');
    self.handpos = '-396 194 72';
    self.handvel = '-10 0 10';
    MVR_ForceHand(FALSE);
    PistolAssert(self.mainhand_fgtarget == round, "force grab targets a loose pistol round");
    self.button0 = TRUE;
    MVR_ForceHand(FALSE);
    PistolAssert(self.mainhand_fgpulled == round, "force grab flings a loose pistol round");
    round.mvr_fg_elapsed = round.mvr_fg_duration - frametime;
    self.handpos = round.origin;
    self.vrbits0 |= 8;
    MVR_ForceHand(FALSE);
    PistolAssert(self.mvr_pistol_round[0] == round && !self.mainhand_fgpulled, "force catch holds the round");
    self.mainhand_hotspot = 12;
    self.button0 = FALSE;
    self.vrbits0 = MVR_TRACKED;
    MVR_PistolFrame();
    PistolAssert(self.mvr_pistol_reserve == 1 && !self.mvr_pistol_round[0], "pouch stores the recovered round");
    MVR_SaveHolsterParms();
    PistolAssert(parm54 == 1, "recovered round survives a map transition");
    self.mvr_pistol_reserve = 0;

    self.vrbits0 = MVR_TRACKED | 8;
    self.mainhand_hotspot = 12;
    self.handpos = self.offhandpos + '0 30 -10';
    MVR_PistolFrame();
    PistolAssert(self.mvr_mag && self.mvr_mag_off && self.mvr_mag.origin == self.handpos,
        "right hand draws a left pistol magazine from the pouch");
    self.mainhand_hotspot = 0;
    self.vrbits0 |= 16;
    self.handpos = self.offhandpos;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_mag && left.mvr_pistol_phase == MVR_NEEDS_SLIDE,
        "right hand seats the magazine in the left pistol");

    self.vrbits0 = MVR_TRACKED;
    self.handpos = self.offhandpos + '0 0 2';
    self.button0 = TRUE;
    MVR_PistolFrame();
    PistolAssert(left.mvr_slide_grab && !self.mvr_slide_grab, "right trigger grabs only the left slide");
    self.handpos_x -= 2;
    MVR_PistolFrame();
    PistolAssert(left.mvr_slide_back && left.mvr_slide_travel > 0, "right hand pulls left slide back");
    self.button0 = FALSE;
    MVR_PistolFrame();
    PistolAssert(!left.mvr_slide_grab && !left.mvr_pistol_phase && left.pistol_ammo_count == 10,
        "right hand release chambers the left pistol");
    left.mvr_slide_travel = 0;
    self.handpos = self.offhandpos + '0 0 2';
    self.button0 = TRUE;
    MVR_PistolFrame();
    self.handpos_x -= 2;
    MVR_PistolFrame();
    round = find(world, classname, "mvr_live_pistol");
    PistolAssert(round && left.mvr_seated_rounds == 9 && !left.pistol_ammo_count,
        "racking with a magazine ejects one round and retains the balance");
    self.button0 = FALSE;
    MVR_PistolFrame();
    PistolAssert(left.pistol_ammo_count == 9, "slide return feeds the next round");
    self.handpos = round.origin;
    self.vrbits0 |= 8;
    MVR_PistolFrame();
    self.handpos = self.offhandpos - '0 0 2';
    self.vrbits0 = MVR_TRACKED;
    MVR_PistolFrame();
    PistolAssert(left.pistol_ammo_count == 10, "recovered round can top up a seated magazine");

    left.mvr_slide_travel = left.attack_finished = 0;
    self.button3 = TRUE;
    W_WeaponFrame();
    PistolAssert(left.pistol_ammo_count == 9 && self.pistol_ammo_count == 1, "left pistol fires after right hand reload");

    Eject_BulletCasing();
    entity casing = find(world, classname, "casing");
    PistolAssert(casing && casing.model == "progs/mvr_pistol_casing.mdl", "VR firing uses the compact brass model");
    remove(casing);
    self.vrbits0 = 0;
    Eject_BulletCasing();
    casing = find(world, classname, "casing");
    PistolAssert(casing && casing.model == "progs/bullet_casing.mdl", "flatscreen firing uses the original brass model");
    remove(casing);

    self.weapon = IT_NO_WEAPON;
    entity loose_mag = spawn();
    setmodel(loose_mag, "progs/pistol_mag.mdl");
    loose_mag.count = 7;
    MVR_DropPistolMag(loose_mag, '0 0 0', '0 0 0');
    PistolTestForceCatchMag(loose_mag, FALSE);
    PistolAssert(self.mvr_mag == loose_mag && self.mvr_mag_off && loose_mag.count == 7,
        "force catch holds a pistol magazine for the left pistol");
    self.mvr_mag = world;
    remove(loose_mag);

    self.mvr_offweapon = world;
    self.weapon2 = 0;
    self.weapon = IT_NO_WEAPON;
    loose_mag = spawn();
    setmodel(loose_mag, "progs/pistol_mag.mdl");
    loose_mag.count = 4;
    MVR_DropPistolMag(loose_mag, '0 0 0', '0 0 0');
    PistolTestForceCatchMag(loose_mag, TRUE);
    MVR_PistolFrame();
    PistolAssert(self.mvr_mag == loose_mag && loose_mag.count == 4, "empty-handed force catch retains magazine");
    self.vrbits0 = MVR_TRACKED;
    self.offhand_hotspot = 0;
    MVR_PistolFrame();
    self.handpos = loose_mag.origin;
    self.vrbits0 |= 8;
    MVR_PistolFrame();
    PistolAssert(self.mvr_mag == loose_mag && self.mvr_mag_off, "right hand can grab a loose magazine without a pistol");
    self.mainhand_hotspot = 12;
    float reserve_before = self.mvr_pistol_reserve;
    self.vrbits0 = MVR_TRACKED;
    MVR_PistolFrame();
    PistolAssert(!self.mvr_mag && self.mvr_pistol_reserve == reserve_before + 4, "recovered rounds go into pouch");
    self.mainhand_hotspot = 0;
    self.weapon = IT_NAILGUN;
    self.nail_main = spawn();
    loose_mag = spawn();
    setmodel(loose_mag, "progs/mvr_nailmag.mdl");
    loose_mag.nail_rounds = 13;
    MVR_DropNailMag(loose_mag, '0 0 0', '0 0 0');
    self.nail_main.spiker = TRUE;
    PistolAssert(!MVR_Pullable(loose_mag, TRUE), "Spiker rejects a standard nail magazine");
    self.nail_main.spiker = FALSE;
    PistolTestForceCatchMag(loose_mag, TRUE);
    PistolAssert(self.nail_mag == loose_mag && loose_mag.owner == self.nail_main && loose_mag.nail_rounds == 13,
        "force catch holds a standard nail magazine with the original ammo");
    self.nail_mag = world;
    remove(loose_mag);

    self.weapon = IT_NO_WEAPON;
    self.weapon2 = IT_NAILGUN;
    self.nail_off = self.nail_main;
    self.nail_main = world;
    self.nail_off.spiker = TRUE;
    loose_mag = spawn();
    setmodel(loose_mag, "progs/spikermag.mdl");
    loose_mag.spiker = TRUE;
    MVR_DropNailMag(loose_mag, '0 0 0', '0 0 0');
    PistolTestForceCatchMag(loose_mag, FALSE);
    PistolAssert(self.nail_mag == loose_mag && loose_mag.owner == self.nail_off && !loose_mag.nail_rounds,
        "force catch can recover an empty Spiker magazine with the right hand");

    self.movetype = MOVETYPE_NONE;
    self = saved;
    localcmd("echo PISTOL_TEST_PASS "); localcmd(ftos(pistol_test_checks)); localcmd(" checks\nquit\n");
}

