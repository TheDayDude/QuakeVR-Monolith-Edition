// The same reload and fire routines run with the holding hand as their
// primary pose. Keep the player's actual hand fields outside that call.
.float mvr_using_offhand;
.float mvr_held_gun_trigger;

float(float off) MVR_SupportHoldingPart =
{
    float holder = self.mvr_offweapon ? self.mvr_offweapon.weapon : 0;
    return ((self.flak_held || self.flak_stroke) && off != (holder == IT_SUPER_SHOTGUN)) ||
        ((self.rebar_bundle || self.rebar_pull) && off != (holder == IT_SUPER_NAILGUN)) ||
        (self.knight_stroke && fabs(self.knight_active) == WID_TRENCH && off == (self.knight_active > 0)) ||
        (self.mmml_held && off != (holder == IT_ROCKET_LAUNCHER)) ||
        (self.gren_held && off != (holder == IT_GRENADE_LAUNCHER));
}

float() MVR_GunSupportBusy =
{
    return (self.vrbits0 & 131072) ||
        (!self.mvr_using_offhand && (self.nail_off || self.mvr_offweapon ||
         self.nail_mag || self.mvr_pistol_round[1] || (self.mvr_mag && !self.mvr_mag_off)));
}

void() MVR_SwapGunHandInputs =
{
    vector pos = self.handpos, rot = self.handrot;
    vector muzzle = self.muzzlepos, shot = self.shotrot;
    float hotspot = self.mainhand_hotspot, trigger = self.button0;
    self.handpos = self.offhandpos;
    self.handrot = self.offhandrot;
    self.muzzlepos = self.offmuzzlepos;
    self.shotrot = self.offshotrot;
    self.mainhand_hotspot = self.offhand_hotspot;
    self.button0 = self.button3;
    self.offhandpos = pos;
    self.offhandrot = rot;
    self.offmuzzlepos = muzzle;
    self.offshotrot = shot;
    self.offhand_hotspot = hotspot;
    self.button3 = trigger;
}

void(entity gun) MVR_OffGunFrame =
{
    float saved_weapon = self.weapon, saved_frame = self.weaponframe, ammo = self.currentammo;
    float saved_attack_finished = self.attack_finished, saved_attackpressed = self.attackpressed;
    float saved_nextthink = self.nextthink;
    void() saved_think = self.think;
    float bits = self.vrbits0;

    self.mvr_using_offhand = TRUE;
    self.weapon = gun.weapon;
    self.weaponframe = self.weaponframe2;
    self.attack_finished = gun.attack_finished;
    self.attackpressed = gun.mvr_held_gun_trigger;
    MVR_SwapGunHandInputs();
    // The primary grip is the support grip for an off-hand gun.
    self.vrbits0 = (bits &~ (2 | 4 | 131072)) | ((bits & (8 | 16)) / 4) | ((bits & 262144) / 2);
    if ((saved_weapon && saved_weapon != IT_NO_WEAPON) || (self.mvr_mag && self.mvr_mag_off) || self.nail_mag || self.mvr_pistol_round[0] || self.knight_part)
        self.vrbits0 |= 131072;

    switch (gun.weapon) {
        case IT_SUPER_SHOTGUN: MVR_FlakFrame(); break;
        case IT_SUPER_NAILGUN: MVR_RebarFrame(); break;
        case IT_GRENADE_LAUNCHER: MVR_GrenadeFrame(); break;
        case IT_ROCKET_LAUNCHER: MVR_MMMLFrame(); break;
        case IT_LIGHTNING:
            float phase = self.invoker_phase, start = self.invoker_start;
            self.invoker_phase = gun.invoker_phase;
            self.invoker_start = gun.invoker_start;
            if (!self.invoker_phase) self.weaponframe = 95 + mod(floor(time * 10), 16);
            MVR_InvokerFrame();
            gun.invoker_phase = self.invoker_phase;
            gun.invoker_start = self.invoker_start;
            self.invoker_phase = phase;
            self.invoker_start = start;
            break;
    }
    if (gun.weapon != IT_LIGHTNING && self.button0 && !(self.customflags & CFL_WEAPONLOCK))
        W_Attack();
    gun.mvr_held_gun_trigger = self.button0;
    gun.attack_finished = self.attack_finished;
    gun.frame = self.weaponframe2 = self.weaponframe;

    MVR_SwapGunHandInputs();
    self.mvr_using_offhand = FALSE;
    self.weapon = saved_weapon;
    self.weaponframe = saved_frame;
    self.currentammo = ammo;
    self.attack_finished = saved_attack_finished;
    self.attackpressed = saved_attackpressed;
    self.think = saved_think;
    self.nextthink = saved_nextthink;
    self.vrbits0 = bits;
}

void() MVR_SharedGunFrames =
{
    entity gun = self.mvr_offweapon;
    float id = (gun && (self.vrbits0 & MVR_TRACKED)) ? gun.weapon : 0;
    // Each weapon type has one reload state. Update it once in its actual hand.
    if (id != IT_SUPER_SHOTGUN) MVR_FlakFrame();
    if (id != IT_SUPER_NAILGUN) MVR_RebarFrame();
    if (id != IT_GRENADE_LAUNCHER) MVR_GrenadeFrame();
    if (id != IT_ROCKET_LAUNCHER) MVR_MMMLFrame();
    if (id == IT_SUPER_SHOTGUN || id == IT_SUPER_NAILGUN || id == IT_GRENADE_LAUNCHER ||
        id == IT_ROCKET_LAUNCHER || id == IT_LIGHTNING) MVR_OffGunFrame(gun);
}
