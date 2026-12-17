float mvr_test_ran, mvr_test_checks;
void(float ok, string message) MVR_TestAssert =
{
    mvr_test_checks += 1;
    if (!ok) { bprint("HOLSTER TEST FAILED: "); error(message); }
}
void(float off, float hotspot, float bits) MVR_TestGesture =
{
    self.vrbits0 = MVR_TRACKED | bits;
    if (off) self.offhand_hotspot = hotspot;
    else self.mainhand_hotspot = hotspot;
    MVR_HolsterFrame();
}
void() MVR_TestWalkoverWeapon =
{
    entity savedSelf = self, savedOther = other;
    entity player = spawn(), pickup = spawn();
    vector pos = find(world, classname, "info_player_start").origin + '0 0 24';
    player.classname = "player";
    player.health = 100;
    player.vrbits0 = MVR_TRACKED;
    player.animcontroller = spawn();
    player.animcontroller.owner = player;
    player.weapon = player.items = IT_SHOTGUN;
    player.pistol_ammo_count = 4;
    player.offhandpos = pos + '0 0 8';
    pickup.items = IT_SUPER_SHOTGUN;
    pickup.ammo_shells = 16;
    pickup.solid = SOLID_TRIGGER;
    setorigin(pickup, pos);

    self = pickup;
    other = player;
    weapon_touch();
    self = player;
    entity gun = find(world, classname, "mvr_loose_weapon");
    MVR_TestAssert(pickup.solid == SOLID_NOT && gun.weapon == IT_SUPER_SHOTGUN &&
        gun.vr_rigid && gun.solid == SOLID_TRIGGER, "occupied walkover creates a physical flak pickup");
    MVR_TestAssert(player.weapon == IT_SHOTGUN && player.pistol_ammo_count == 4 &&
        !(player.items & IT_SUPER_SHOTGUN) && !player.ammo_shells, "walkover preserves held pistol and its load");
    MVR_TestGesture(TRUE, 0, 2);
    MVR_TestAssert(player.weapon == IT_SHOTGUN && player.weapon2 == IT_SUPER_SHOTGUN &&
        player.mvr_offweapon == gun, "off hand can grab the new gun without switching main hand");
    MVR_TestAssert(player.flak_chamber == 1 && player.flak_tube == 7 && player.ammo_shells == 8 &&
        !gun.ammo_shells, "grabbing the flak transfers its loaded and reserve shells once");
    entity pack = spawn();
    pack.classname = "knight_backpack";
    pack.weapon = WID_TRENCH;
    setorigin(pack, pos);
    player.weapon = IT_NO_WEAPON;
    self = pack;
    KnightPackTouch();
    self = player;
    entity trench = find(world, classname, "mvr_loose_weapon");
    MVR_TestAssert(trench.weapon == WID_TRENCH && trench.knight_loaded[0] == 8 && trench.knight_ready[0] &&
        player.weapon == IT_NO_WEAPON && player.weapon2 == IT_SUPER_SHOTGUN && !player.knight_owned,
        "trenchgun pack drops a loaded gun while the off hand is occupied");
    remove(trench);
    remove(gun);
    remove(player.animcontroller);
    remove(player);
    self = savedSelf;
    other = savedOther;
}
void() MVR_TestNailTransfers =
{
    entity saved = self;
    self = spawn();
    self.animcontroller = spawn();
    self.animcontroller.owner = self;
    self.health = 100;
    self.weapon = IT_NO_WEAPON;
    entity start = find(world, classname, "info_player_start");
    vector pos = start.origin + '0 0 24';
    self.handpos = self.offhandpos = self.muzzlepos = pos;
    self.offmuzzlepos = pos + '0 4 0';
    self.offshotrot = '0 90 0';
    for (float variant = 0; variant <= 1; variant++) {
        entity gun = spawn();
        gun.spiker = variant;
        gun.nail_loaded = gun.nail_ready = TRUE;
        gun.nail_rounds = 17;
        MVR_PutNailDown(gun, pos);
        MVR_TestGesture(TRUE, 0, 2);
        MVR_TestAssert(self.nail_off == gun && !(self.items & IT_NAILGUN), "off-hand pickup keeps one physical gun");
        self.button3 = TRUE;
        MVR_NailFrame();
        self.button3 = FALSE;
        MVR_TestAssert(gun.nail_rounds == 16, "off-hand trigger fires nailgun");
        entity nail = find(world, classname, "nail");
        MVR_TestAssert(nail && nail.origin == self.offmuzzlepos && nail.velocity_y > 1900,
            "off-hand shot uses off-hand muzzle and aim");
        remove(nail);

        // Older saves set the inventory bit even when the off hand owned the only gun.
        if (variant) self.items |= IT_NAILGUN;
        self.vrbits0 = MVR_TRACKED | 4;
        MVR_HolsterFrame();
        MVR_NailFrame();
        // Run another frame with both hands empty, when legacy recovery runs.
        MVR_TestGesture(FALSE, 0, 0);
        MVR_NailFrame();
        MVR_TestAssert(!self.nail_main && !self.nail_off && gun.classname == "mvr_loose_nailgun",
            "off-hand release cannot recreate a nailgun in inventory");

        MVR_TestGesture(FALSE, 0, 8);
        MVR_TestAssert(self.nail_main == gun && self.weapon == IT_NAILGUN && gun.nail_rounds == 16,
            "main hand retrieves the exact dropped gun and its remaining rounds");
        gun.nail_nextshot = 0;
        self.button0 = TRUE;
        MVR_NailFrame();
        self.button0 = FALSE;
        MVR_TestAssert(gun.nail_rounds == 15, "main-hand trigger fires the transferred gun");
        nail = find(world, classname, "nail");
        MVR_TestAssert(nail && nail.origin == self.muzzlepos && nail.velocity_x > 1900,
            "transferred gun uses main-hand muzzle and aim");
        remove(nail);

        self.vrbits0 = MVR_TRACKED | 16;
        MVR_HolsterFrame();
        MVR_NailFrame();
        MVR_TestGesture(TRUE, 0, 2);
        MVR_TestAssert(self.nail_off == gun && !self.nail_main && gun.nail_ready,
            "reverse transfer preserves the same gun and chamber state");
        MVR_ResetNails();
        remove(gun);
    }
    remove(self.animcontroller);
    remove(self);
    self = saved;
}

void() MVR_TestSharedGunHands =
{
    entity saved = self;
    self = spawn();
    self.animcontroller = spawn();
    self.animcontroller.owner = self;
    self.health = 100;
    self.vrbits0 = MVR_TRACKED;
    vector pos = find(world, classname, "info_player_start").origin + '0 0 24';
    self.offhandpos = self.offmuzzlepos = pos;
    self.handpos = pos + '0 16 0';
    self.weapon = IT_NO_WEAPON;
    self.handrot = '0 90 0';
    self.attack_finished = time + 100;
    self.weaponframe = 3;
    self.ammo_shells = 2;

    self.items = IT_SUPER_SHOTGUN;
    MVR_EquipOffPickup(IT_SUPER_SHOTGUN);
    self.flak_chamber = 1;
    self.button3 = TRUE;
    MVR_SharedGunFrames();
    MVR_TestAssert(self.flak_chamber == 2 && self.weapon2 == IT_SUPER_SHOTGUN, "off-hand trigger fires flak");
    MVR_TestAssert(self.weapon == IT_NO_WEAPON && self.weaponframe == 3 && self.handrot == '0 90 0' &&
        self.attack_finished == time + 100, "off-hand shot leaves main-hand pose and cooldown intact");
    self.button3 = FALSE;
    self.mainhand_hotspot = 12;
    self.vrbits0 = MVR_TRACKED | 8;
    MVR_SharedGunFrames();
    // The shell sits inside the grasp, offset from the tracked wrist at yaw 90.
    vector expectedShell = self.handpos + '-0.6 -1.17 -1.98';
    MVR_TestAssert(self.flak_held && self.flak_held_main &&
        vlen(self.flak_held.origin - expectedShell) < 0.01 && self.ammo_shells == 1,
        "main hand reloads the flak held in the off hand");
    MVR_DropFlakShell();
    MVR_ResetHolsters();

    self.vrbits0 = MVR_TRACKED;
    self.button3 = TRUE;
    self.items = IT_SUPER_NAILGUN;
    MVR_EquipOffPickup(IT_SUPER_NAILGUN);
    self.rebar_live = 1;
    MVR_SharedGunFrames();
    MVR_TestAssert(!self.rebar_live && self.weaponframe2 >= 84, "off-hand trigger fires rebar");
    MVR_ResetHolsters();

    self.items = IT_GRENADE_LAUNCHER;
    MVR_EquipOffPickup(IT_GRENADE_LAUNCHER);
    self.gren_loaded = 2;
    MVR_SharedGunFrames();
    MVR_TestAssert(self.gren_loaded == 1, "off-hand trigger fires the grenade launcher");
    MVR_ResetHolsters();

    self.items = IT_ROCKET_LAUNCHER;
    MVR_EquipOffPickup(IT_ROCKET_LAUNCHER);
    self.mmml_loaded = 1;
    MVR_SharedGunFrames();
    MVR_TestAssert(!self.mmml_loaded && self.mmml_remaining == 7, "off-hand trigger starts the missile volley");
    self.mmml_next = time;
    MVR_SharedGunFrames();
    MVR_TestAssert(self.mmml_remaining == 6, "off-hand missile volley continues on the next frame");
    MVR_StopMMML();
    MVR_ResetHolsters();

    self.items = IT_LIGHTNING;
    self.ammo_cells = 2;
    MVR_EquipOffPickup(IT_LIGHTNING);
    MVR_SharedGunFrames();
    entity invoker = self.mvr_offweapon;
    MVR_TestAssert(invoker.invoker_phase == 1, "off-hand trigger starts charging the Invoker");
    invoker.invoker_start = time - 1.4;
    MVR_SharedGunFrames();
    self.button3 = FALSE;
    MVR_SharedGunFrames();
    MVR_TestAssert(self.ammo_cells == 1 && invoker.invoker_phase == 3, "off-hand release fires the charged Invoker");
    MVR_ResetHolsters();

    for (float weapon_id = WID_TRENCH; weapon_id <= WID_QUAD; weapon_id++) {
        float k = weapon_id - WID_TRENCH;
        MVR_EquipOffPickup(weapon_id);
        self.knight_loaded[k] = 2;
        self.knight_ready[k] = 1;
        self.button3 = FALSE;
        KnightFrame();
        self.button3 = TRUE;
        KnightFrame();
        MVR_TestAssert(self.knight_loaded[k] == 1, "each knight weapon fires from the off hand");
        MVR_ResetHolsters();
    }
    KnightClearHands();
    remove(self.animcontroller);
    remove(self);
    self = saved;
}

void() MVR_TestSupportCarry =
{
    entity saved = self;
    self = spawn();
    self.animcontroller = spawn();
    self.animcontroller.owner = self;
    self.health = 100;
    self.vrbits0 = MVR_TRACKED;
    self.items = IT_SHOTGUN;
    W_ChangeWeapon(IT_SHOTGUN, TRUE);
    self.pistol_ammo_count = 7;

    // Simulate the engine confirming an existing grip, then use real grip edges.
    MVR_TestAssert(MVR_TransferWeapon(FALSE, IT_SHOTGUN, TRUE), "transfer to support hand");
    MVR_TestAssert(self.weapon == IT_NO_WEAPON && MVR_Carrying(TRUE) &&
        self.mvr_offweapon.pistol_ammo_count == 7 && !self.pistol_ammo_count, "support carry has one load");
    self.button3 = TRUE;
    MVR_FireOffPistol();
    self.button3 = FALSE;
    MVR_TestGesture(FALSE, 7, 8 | 2 | 4);
    MVR_TestAssert(MVR_Carrying(TRUE) && self.mvr_offweapon.pistol_ammo_count == 7,
        "palm contact and support trigger cannot take the handle");
    MVR_TestGesture(FALSE, MVR_CARRIED_GRIP, 8 | 16 | 2 | 4);
    MVR_TestAssert(MVR_Carrying(TRUE) && self.weapon == IT_NO_WEAPON, "closed hand passing through handle does not take it");
    MVR_TestGesture(FALSE, MVR_CARRIED_GRIP, 8 | 2 | 4);
    MVR_TestAssert(self.weapon == IT_SHOTGUN && !self.weapon2 && !MVR_Carrying(FALSE) &&
        !MVR_Carrying(TRUE) && self.pistol_ammo_count == 7, "fresh grip restores handle and original load");

    W_ChangeWeapon(IT_NO_WEAPON, TRUE);
    self.items |= IT_SUPER_SHOTGUN;
    MVR_EquipOffPickup(IT_SUPER_SHOTGUN);
    self.flak_chamber = 1;
    self.flak_tube = 4;
    MVR_TestAssert(MVR_TransferWeapon(TRUE, IT_SUPER_SHOTGUN, TRUE) && MVR_Carrying(FALSE),
        "reverse support carry");
    self.button0 = TRUE;
    W_WeaponFrame();
    self.button0 = FALSE;
    MVR_TestAssert(self.flak_chamber == 1 && self.flak_tube == 4, "support hand stays off the controls");
    MVR_TestGesture(TRUE, MVR_CARRIED_GRIP, 2 | 8 | 16);
    MVR_TestAssert(self.weapon2 == IT_SUPER_SHOTGUN && !MVR_Carrying(TRUE) &&
        self.weapon == IT_NO_WEAPON && !MVR_Carrying(FALSE), "off hand retakes handle");
    MVR_TransferWeapon(TRUE, IT_SUPER_SHOTGUN, TRUE);
    MVR_TestGesture(FALSE, 3, 16);
    MVR_TestAssert(self.mvr_holsters[0] && !MVR_Carrying(FALSE), "stowing ends support carry");
    MVR_TestGesture(FALSE, 3, 8);
    MVR_TestAssert(self.weapon == IT_SUPER_SHOTGUN && !MVR_Carrying(FALSE), "draw returns to handle");
    MVR_ResetHolsters();
    remove(self.animcontroller);
    remove(self);
    self = saved;
}

void() MVR_RunHolsterTests =
{
    if (mvr_test_ran) return;
    mvr_test_ran = TRUE;
    entity saved = self;
    self = spawn();
    self.animcontroller = spawn();
    self.animcontroller.owner = self;
    self.items = IT_WEAPONS;
    self.health = 100;
    self.vrbits0 = MVR_TRACKED;
    cvar_set("vr_holster_haptics", "2");
    // Every generic weapon: release into every slot, hover, draw into either hand, reholster, draw main.
    for (float w = 1; w <= 8; w += 1) {
        for (float i = 0; i < 6; i += 1) {
            float hs = i < 4 ? i+3 : i+4;
            float id = weaponsclass[w].id;
            self.nail_main = world;
            self.mvr_drawing = TRUE;
            W_ChangeWeapon(id,TRUE);
            self.mvr_drawing = FALSE;
            if (id == IT_NAILGUN) {
                self.nail_main = spawn();
                self.nail_main.weapon = id;
                self.nail_main.nail_loaded = self.nail_main.nail_ready = 1;
                self.nail_main.nail_rounds = 17;
            }
            string mdl = id == IT_SHOTGUN ? MVR_HolsterModel(id, FALSE) : self.weaponmodel;
            MVR_TestGesture(FALSE,hs,8);
            MVR_TestAssert(self.mvr_hover_main == i+1,"held hover target");
            MVR_TestGesture(FALSE,hs,16);
            entity gun = self.mvr_holsters[i];
            MVR_TestAssert(gun && gun.weapon == id,"release stores weapon");
            MVR_TestAssert(self.weapon == IT_NO_WEAPON && !self.nail_main,"release empties hand");
            MVR_TestAssert(MVR_WeaponStored(id),"stored inventory unavailable");
            MVR_TestGesture(TRUE,hs,0);
            MVR_TestAssert(self.mvr_hover_off == i+1,"empty offhand hover");
            MVR_TestGesture(TRUE,hs,2);
            MVR_TestAssert(!self.mvr_holsters[i] && self.weapon2 == id,"offhand draw transfers");
            MVR_TestAssert(self.weaponmodel2 == mdl,"offhand model preserved");
            MVR_TestGesture(TRUE,hs,4);
            MVR_TestAssert(self.mvr_holsters[i] && !self.weapon2,"offhand release stores");
            MVR_TestGesture(FALSE,hs,8);
            MVR_TestAssert(!self.mvr_holsters[i] && self.weapon == id,"main draw transfers");
            MVR_TestAssert(self.mvr_holster_used & 2,"draw consumes grip");
            if (id == IT_NAILGUN) {
                MVR_TestAssert(self.nail_main == gun && gun.nail_rounds == 17 && gun.nail_ready,"nail identity and load preserved");
                remove(gun);
                self.nail_main = world;
            }
        }
    }
    // Storing a different inventory weapon must not discard a previously acquired nailgun's record.
    self.nail_main = spawn();
    self.nail_main.weapon = IT_NAILGUN;
    self.nail_main.nail_rounds = 13;
    entity cachedNail = self.nail_main;
    self.mvr_drawing = TRUE;
    W_ChangeWeapon(IT_SHOTGUN,TRUE);
    self.mvr_drawing = FALSE;
    MVR_TestGesture(FALSE,3,16);
    MVR_TestAssert(self.nail_main == cachedNail && cachedNail.nail_rounds == 13,"other weapon storage preserves nail inventory record");
    MVR_ResetHolsters();
    remove(cachedNail);
    self.nail_main = world;
    // Occupied slot does not overwrite either gun; busy hands cannot draw or hover.
    self.items |= IT_SHOTGUN;
    self.mvr_drawing = TRUE;
    W_ChangeWeapon(IT_SHOTGUN,TRUE);
    self.mvr_drawing = FALSE;
    MVR_TestGesture(FALSE,3,16);
    entity pistol = self.mvr_holsters[0];
    W_ChangeWeapon(IT_AXE,TRUE);
    MVR_TestGesture(FALSE,3,16);
    MVR_TestAssert(self.weapon == IT_AXE && self.mvr_holsters[0] == pistol,"full slot rejects release");
    MVR_TestAssert(!self.mvr_hover_main,"full slot does not buzz held gun");
    W_ChangeWeapon(IT_NO_WEAPON,TRUE);
    MVR_TestGesture(FALSE,3,8 | 262144);
    MVR_TestAssert(self.weapon == IT_NO_WEAPON && self.mvr_holsters[0] == pistol,"busy hand cannot draw");
    MVR_TestAssert(!self.mvr_hover_main,"busy hand cannot hover");
    // Two hands grabbing the same slot in one frame yields exactly one weapon.
    self.offhand_hotspot = self.mainhand_hotspot = 3;
    self.vrbits0 = MVR_TRACKED | 8 | 2;
    MVR_HolsterFrame();
    MVR_TestAssert(self.weapon == IT_SHOTGUN && !self.weapon2 && !self.mvr_holsters[0],"simultaneous draw is atomic");
    MVR_TestGesture(FALSE,3,16);
    // Nailgun drop code must ignore a draw's grip edge.
    MVR_TestGesture(FALSE,3,8);
    self.handpos = '10000 10000 10000';
    MVR_PistolFrame();
    MVR_TestAssert(self.weapon == IT_SHOTGUN,"pickup handler cannot replace draw");
    // Off-hand gun handoff.
    MVR_TestGesture(FALSE,3,16);
    MVR_TestGesture(TRUE,3,2);
    MVR_TestGesture(FALSE,7,8);
    MVR_TestAssert(self.weapon == IT_SHOTGUN && !self.weapon2 && !self.mvr_offweapon,"offhand pass to main");
    // A loose pistol can be carried alongside the main pistol without replacing its load.
    entity player = self, savedOther = other;
    player.classname = "player";
    self.pistol_ammo_count = 4;
    entity pickup = spawn();
    pickup.items = IT_SHOTGUN;
    pickup.solid = SOLID_TRIGGER;
    self = pickup;
    other = player;
    weapon_touch();
    self = player;
    other = savedOther;
    entity spare = find(world, classname, "mvr_loose_weapon");
    MVR_TestAssert(pickup.solid == SOLID_NOT && spare && spare.weapon == IT_SHOTGUN,"map pickup drops a loose pistol");
    MVR_TestAssert(spare.vr_rigid && spare.solid == SOLID_TRIGGER && spare.modelindex,"spare is a physical pickup");
    MVR_TestAssert(MVR_CanPickUpLooseWeapon(TRUE, spare) && !MVR_CanPickUpLooseWeapon(FALSE, spare),"spare can be grabbed with free off hand");
    MVR_PickUpLooseWeapon(TRUE, spare);
    MVR_TestAssert(self.mvr_offweapon == spare && self.weapon2 == IT_SHOTGUN,"spare is held in off hand");
    MVR_TestAssert(self.pistol_ammo_count == 4 && spare.pistol_ammo_count == 10 && !MVR_WeaponStored(IT_SHOTGUN),"pistols retain independent loads");
    MVR_SaveHolsterParms();
    MVR_ResetHolsters();
    MVR_RestoreHolsterParms();
    MVR_TestAssert(self.mvr_offweapon.pistol_ammo_count == 10 && self.pistol_ammo_count == 4,"spare load survives level transition");
    MVR_TestGesture(FALSE,3,16);
    MVR_TestGesture(FALSE,7,8);
    MVR_TestAssert(self.weapon == IT_SHOTGUN && !self.weapon2 && self.pistol_ammo_count == 10,"spare equips and brings its own load");
    MVR_TestAssert(self.mvr_holsters[0].pistol_ammo_count == 4,"original pistol keeps its load in holster");
    // Persist all six slots, off hand, and nailgun's identity/state across a level reconstruction.
    MVR_ResetHolsters();
    for (float j = 0; j < 6; j += 1) {
        self.mvr_holsters[j] = MVR_RestoreHolstered(j+1,0,j);
    }
    entity spikerGun = MVR_RestoreHolstered(9,17+32+64+128,2);
    MVR_HolsterEquip(TRUE,spikerGun);
    self.pistol_ammo_count = 7;
    self.mvr_pistol_phase = 2;
    MVR_SaveHolsterParms();
    MVR_ResetNails();
    MVR_ResetHolsters();
    MVR_RestoreHolsterParms();
    for (float k = 0; k < 6; k += 1) {
        MVR_TestAssert(self.mvr_holsters[k].weapon == weaponsclass[k+1].id,"level restore weapon type");
        MVR_TestAssert(self.mvr_holsters[k].frame == k,"level restore pose");
    }
    MVR_TestAssert(self.nail_off && self.nail_off.spiker && self.nail_off.spiker_safe && self.nail_off.nail_rounds == 17 && self.nail_off.nail_ready,"level restore Spiker state");
    MVR_TestAssert(self.pistol_ammo_count == 7 && self.mvr_pistol_phase == 2,"level restore pistol reload state");
    MVR_ResetNails();
    MVR_ResetHolsters();
    MVR_TestAssert(!self.holsterweapon0 && !self.holsterweapon5 && !self.weapon2,"cleanup clears rendered slots");
    MVR_TestNailTransfers();
    MVR_TestSharedGunHands();
    MVR_TestSupportCarry();
    MVR_TestWalkoverWeapon();
    localcmd("echo HOLSTER_TEST_PASS "); localcmd(ftos(mvr_test_checks)); localcmd(" checks\n");
    self = saved;
    localcmd("quit\n");
}
