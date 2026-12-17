// Dedicated fixture. In a test copy of mvr_holsters.qc replace the
// weapondrawnpose builtin body with {return CarryTestPose(player, hand, what);}.
// Append this file to progs.src and call MVR_RunCarryReloadTests from StartFrame.
float carry_test_ran;
vector(entity player, float hand, float what) CarryTestPose =
{
    if (hand != 0 || !(player.weaponflags2 & MVR_FOREGRIP_CARRIED)) return '0 0 0';
    if (what == 2) return '1 0 0';
    if (what == 1) return '0 90 0';
    return '-396 194 72';
}

void() MVR_RunCarryReloadTests =
{
    if (carry_test_ran) return;
    carry_test_ran = TRUE;
    entity saved = self;
    self = spawn();
    self.animcontroller = spawn();
    self.animcontroller.owner = self;
    self.health = 100;
    self.weapon = IT_NO_WEAPON;
    self.vrbits0 = MVR_TRACKED | 2 | 4;
    // The support controller is far from the rendered handle and turned away.
    vector handle = '-396 194 72';
    self.offhandpos = handle + '4 15 2';
    self.offhandrot = '30 180 45';
    self.ammo_rockets = 12;
    self.ammo_nails = 60;
    self.ammo_shells = 10;
    self.button3 = TRUE;
    MVR_EquipOffPickup(IT_SHOTGUN);
    self.weaponflags2 = MVR_FOREGRIP_CARRIED;
    entity pistol = self.mvr_offweapon;
    pistol.mvr_pistol_phase = MVR_NO_MAG;
    self.handpos = handle + '0 2.6 4';
    MVR_HoldPistolRound(FALSE, spawn());
    MVR_PistolFrame();
    MVR_FireOffPistol();
    if (pistol.pistol_ammo_count != 1 || self.mvr_pistol_round[0]) error("carried single round");
    pistol.mvr_pistol_phase = 0;
    pistol.pistol_ammo_count = 7;
    self.handpos = handle - '0 0 2';
    self.mainhand_hotspot = MVR_CARRIED_GRIP;
    self.vrbits0 |= 8 | 1048576;
    MVR_HolsterFrame();
    MVR_PistolFrame();
    if (!MVR_Carrying(TRUE) || !self.mvr_mag || self.mvr_mag.count != 6 ||
        pistol.pistol_ammo_count != 1) error("free-hand eject and catch");
    self.vrbits0 &~= 1048576;
    self.vrbits0 |= 16;
    self.handpos_z -= 8;
    MVR_PistolFrame();
    self.handpos_z += 8;
    MVR_PistolFrame();
    if (self.mvr_mag || pistol.pistol_ammo_count != 7) error("carried magazine reinsertion");
    self.vrbits0 = MVR_TRACKED | 2 | 4;
    MVR_ResetHolsters();

    MVR_EquipOffPickup(IT_SUPER_NAILGUN);
    self.weaponflags2 = MVR_FOREGRIP_CARRIED;
    self.mainhand_hotspot = 12;
    self.vrbits0 |= 8;
    MVR_SharedGunFrames();
    if (!self.rebar_bundle) error("carried rebar pouch");
    self.vrbits0 |= 16;
    self.mainhand_hotspot = 0;
    self.handpos = handle + '3.85 8.8 0.55';
    MVR_SharedGunFrames();
    if (self.rebar_bundle || self.rebar_rounds != 6) error("carried rebar feed side");
    self.handpos = handle + '-4.4 10.45 -1.1';
    MVR_SharedGunFrames();
    self.handpos_y -= 3;
    MVR_SharedGunFrames();
    self.handpos_y += 3;
    MVR_SharedGunFrames();
    if (!self.rebar_live || self.rebar_rounds != 5) error("carried rebar pull");
    MVR_ResetHolsters();

    for (float id = IT_GRENADE_LAUNCHER; id <= IT_ROCKET_LAUNCHER; id *= 2) {
        MVR_EquipOffPickup(id);
        self.weaponflags2 = MVR_FOREGRIP_CARRIED;
        self.mainhand_hotspot = 12;
        self.vrbits0 &~= 16;
        MVR_SharedGunFrames();
        self.mainhand_hotspot = 0;
        self.vrbits0 |= 16;
        self.handpos = handle + (id == IT_GRENADE_LAUNCHER ? '0 6.42 4.86' : '-5.85 8.58 4.68');
        MVR_SharedGunFrames();
        if (id == IT_GRENADE_LAUNCHER && self.gren_loaded != 1) error("carried canister");
        if (id == IT_ROCKET_LAUNCHER && !self.mmml_loaded) error("carried rack");
        MVR_ResetHolsters();
    }

    self.vrbits0 = MVR_TRACKED | 2 | 4;
    for (float k = 0; k <= 1; k++) {
        MVR_EquipOffPickup(WID_TRENCH+k);
        self.weaponflags2 = MVR_FOREGRIP_CARRIED;
        self.knight_ready[k] = 1;
        self.knight_loaded[k] = 6;
        self.button0 = TRUE;
        self.attackpressed = FALSE;
        self.handpos = handle + (k ? '0 4.78 0.9' : '0 4.2 1.96');
        KnightFrame();
        if (!self.knight_mag[0] || self.knight_loaded[k] != 1) error("carried magazine removal");
        self.handpos_z -= 3;
        KnightFrame();
        self.handpos_z += 3;
        KnightFrame();
        if (self.knight_mag[0] || self.knight_loaded[k] != 6) error("carried magazine return");
        self.button0 = FALSE;
        MVR_ResetHolsters();
    }
    if (self.offhandpos != handle + '4 15 2' || self.offhandrot != '30 180 45')
        error("support tracking was overwritten");
    remove(self.animcontroller);
    remove(self);
    self = saved;
    localcmd("echo CARRY_RELOAD_PASS\nquit\n");
}
