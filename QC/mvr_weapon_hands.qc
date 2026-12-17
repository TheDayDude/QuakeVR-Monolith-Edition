// The same reload and fire routines run with the holding hand as their
// primary pose. Keep the player's actual hand fields outside that call.
.float mvr_using_offhand;
.float mvr_held_gun_trigger;

// A support carry keeps the previous handle's pose and handedness. Use the
// rendered model for interaction points, without moving either tracked palm.
// Shared gun routines have already swapped an off-hand holder into handpos.
.float mvr_carry_mirrored;

float(float off) MVR_ReloadReady =
{
    if (!MVR_Carrying(off)) return TRUE;
    // The new pose first reaches the renderer after the handoff frame.
    return weapondrawnpose(self, !off, 2) != '0 0 0';
}

vector(float off) MVR_ReloadOrigin =
{
    if (MVR_Carrying(off)) return weapondrawnpose(self, !off, 0);
    return (off && !self.mvr_using_offhand) ? self.offhandpos : self.handpos;
}

vector(float off) MVR_ReloadAngles =
{
    if (MVR_Carrying(off)) return weapondrawnpose(self, !off, 1);
    return (off && !self.mvr_using_offhand) ? self.offhandrot : self.handrot;
}

float(float off) MVR_ReloadMirrored =
{
    return MVR_Carrying(off) ? self.mvr_carry_mirrored : off;
}

// While carried, either controller can operate the secondary button. A
// second equipped weapon still owns its own button.
float(float off) MVR_SecondaryMask =
{
    float otherId = off ? self.weapon : self.weapon2;
    if (MVR_Carrying(off) && (!otherId || otherId == IT_NO_WEAPON))
        return 524288 | 1048576;
    return off ? 524288 : 1048576;
}

float(float off) MVR_SupportHoldingPart =
{
    entity rifle = off ? self.nail_main : self.nail_off;
    if (rifle && rifle.spiker && (rifle.spiker_mag_grab || rifle.nail_pull)) return TRUE;
    float holder = self.mvr_offweapon ? self.mvr_offweapon.weapon : 0;
    return self.knight_mag[off] || ((self.flak_held || self.flak_stroke) && off != (holder == IT_SUPER_SHOTGUN)) ||
        ((self.rebar_bundle || self.rebar_pull) && off != (holder == IT_SUPER_NAILGUN)) ||
        (self.knight_stroke && fabs(self.knight_active) >= WID_TRENCH && fabs(self.knight_active) <= WID_PLASMA && off == (self.knight_active > 0)) ||
        (self.mmml_held && off != (holder == IT_ROCKET_LAUNCHER)) ||
        (self.gren_held && off != (holder == IT_GRENADE_LAUNCHER));
}

float() MVR_GunSupportBusy =
{
    return !MVR_ReloadReady(self.mvr_using_offhand) || (self.vrbits0 & 131072) ||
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
    float saved_attackhold = self.attackhold;
    float saved_nextthink = self.nextthink;
    void() saved_think = self.think;
    float bits = self.vrbits0;

    self.mvr_using_offhand = TRUE;
    self.weapon = gun.weapon;
    self.weaponframe = self.weaponframe2;
    self.attack_finished = gun.attack_finished;
    self.attackpressed = gun.mvr_held_gun_trigger;
    MVR_SwapGunHandInputs();
    self.attackhold = self.button0 && self.attackpressed;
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
    if (!MVR_Carrying(TRUE) && gun.weapon != IT_LIGHTNING && self.button0 && !(self.customflags & CFL_WEAPONLOCK))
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
    self.attackhold = saved_attackhold;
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

.vector mvr_fist_last[2], mvr_fist_origin[2];
.float mvr_fist_time[2], mvr_fist_hit[2], mvr_fist_yaw[2];

void(float off) MVR_PunchHand =
{
    float id = off ? self.weapon2 : self.weapon;
    if (!(self.vrbits0 & MVR_TRACKED) || !(self.vrbits0 & (off ? 2 : 8)) ||
        (id && id != IT_NO_WEAPON) || (self.vrbits0 & (off ? 131072 : 262144)) ||
        self.mvr_pistol_round[off] || (self.mvr_mag && off != self.mvr_mag_off) ||
        self.nail_mag || MVR_SupportHoldingPart(off) ||
        (self.knight_part && off == (self.knight_active > 0)) ||
        (off ? self.offhand_fgpulled : self.mainhand_fgpulled) ||
        self.health <= 0 || self.customflags & CFL_WEAPONLOCK) {
        self.mvr_fist_time[off] = self.mvr_fist_hit[off] = 0;
        return;
    }

    vector palm = off ? self.offhandpos : self.handpos;
    vector velocity = off ? self.offhandvel : self.handvel;
    vector previous = self.mvr_fist_last[off] + self.origin - self.mvr_fist_origin[off];
    float elapsed = time - self.mvr_fist_time[off];
    float yawstep = fabs(self.vryaw - self.mvr_fist_yaw[off]);
    float sampled = self.mvr_fist_time[off];
    self.mvr_fist_last[off] = palm;
    self.mvr_fist_origin[off] = self.origin;
    self.mvr_fist_time[off] = time;
    self.mvr_fist_yaw[off] = self.vryaw;
    float speed = vlen(velocity);
    if (speed < 0.8) self.mvr_fist_hit[off] = FALSE;
    if (!sampled || elapsed <= 0 || elapsed > 0.12 || yawstep > 15 ||
        speed < 1.5 || self.mvr_fist_hit[off]) return;
    vector motion = palm - previous;
    if (vlen(motion) < 0.1 || vlen(motion) > 48) return;
    traceline2(previous, palm + normalize(motion) * 4, self, 2560);
    if (trace_fraction == 1 || trace_startsolid) return;
    entity target = trace_ent;
    self.mvr_fist_hit[off] = TRUE;
    haptic(!off, 0, 0.06, 0, 0.55);
    if (!target.takedamage) return;
    self.show_hostile = time + 1;
    T_Damage(target, self, self, has_berserk(self) ? 480 : 48, DMGTYPE_MELEE);
}
