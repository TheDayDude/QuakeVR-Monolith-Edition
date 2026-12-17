.float vrbits0, button3, offhand_hotspot;
.vector handpos, handrot, offhandpos, muzzlepos, shotrot;
.float mvr_pistol_phase, mvr_grabbing_weapon, mvr_eject_down, mvr_slide_down;
.float mvr_slide_grab, mvr_slide_back, mvr_slide_start;
.float mvr_slide_travel;
.float mvr_pistol_reserve, mvr_seated_rounds, mvr_mag_off;
.float mvr_pistol_offpressed, mvr_pistol_anim_end;
.float mvr_grabbing_offhand, mvr_received_pistol_ammo;
.vector vr_spin;
.entity mvr_mag, nail_main, nail_off, nail_mag;
.entity mvr_pistol_round[2];
float MVR_TRACKED = 16384;
float MVR_NO_MAG = 1;
float MVR_NEEDS_SLIDE = 2;

void(float off) MVR_PositionPistolMag =
{
    setorigin(self.mvr_mag, off ? self.handpos : self.offhandpos);
    MVR_SwingHeldAmmo(self.mvr_mag, off ? self.handrot : self.offhandrot);
}

void(entity mag, float off) MVR_HoldPistolMag =
{
    self.mvr_mag = mag;
    self.mvr_mag_off = off;
    mag.classname = "mvr_held_mag";
    mag.owner = self;
    mag.movetype = MOVETYPE_NONE;
    mag.solid = SOLID_NOT;
    mag.vr_rigid = FALSE;
    mag.flags &~= FL_ONGROUND;
    mag.velocity = mag.avelocity = mag.vr_spin = '0 0 0';
    mag.mvr_held_ammo_forward = '0 0 0';
    mag.nextthink = 0;
    MVR_PositionPistolMag(off);
}

void(entity mag, vector release_velocity, vector spin) MVR_DropPistolMag =
{
    mag.classname = "mvr_loose_pistolmag";
    mag.owner = world;
    mag.movetype = MOVETYPE_TOSS;
    mag.solid = SOLID_TRIGGER;
    mag.vr_rigid = TRUE;
    mag.velocity = release_velocity;
    mag.avelocity = '0 0 0';
    mag.vr_spin = spin;
    setsize(mag, '-1 -1 -2', '1 1 2');
    mag.think = SUB_Remove;
    mag.nextthink = time + 60;
}

// With a seated magazine and a closed slide, the count includes the chamber.
float(entity gun) MVR_PistolHasRound =
{
    return gun.mvr_pistol_phase != MVR_NEEDS_SLIDE && gun.pistol_ammo_count > 0;
}

void(entity gun) MVR_FeedPistol =
{
    if (gun.mvr_pistol_phase != MVR_NEEDS_SLIDE) return;
    gun.mvr_pistol_phase = 0;
    gun.pistol_ammo_count = gun.mvr_seated_rounds;
    gun.mvr_seated_rounds = 0;
    if (gun == self) self.currentammo = gun.pistol_ammo_count;
}

void(entity round, vector toss_velocity) MVR_DropPistolRound =
{
    round.classname = "mvr_live_pistol";
    round.owner = world;
    round.movetype = MOVETYPE_BOUNCE;
    round.solid = SOLID_TRIGGER;
    round.velocity = toss_velocity;
    round.avelocity = '150 100 270';
    setorigin(round, round.origin);
}

void(float off, entity round) MVR_HoldPistolRound =
{
    self.mvr_pistol_round[off] = round;
    round.classname = "mvr_held_pistol_round";
    round.owner = self;
    round.movetype = MOVETYPE_NONE;
    round.solid = SOLID_NOT;
    round.flags &~= FL_ONGROUND;
    round.velocity = round.avelocity = '0 0 0';
    setorigin(round, off ? self.offhandpos : self.handpos);
}

float(entity gun, vector delta, float load) MVR_ReturnPistolRound =
{
    float chamber = MVR_PistolHasRound(gun);
    if (!chamber && vlen(delta - (v_forward*2.6 + v_up*4)) < 3) {
        if (!load) return TRUE;
        gun.pistol_ammo_count = 1;
        if (gun.mvr_pistol_phase == MVR_NEEDS_SLIDE) {
            gun.pistol_ammo_count += gun.mvr_seated_rounds;
            gun.mvr_seated_rounds = gun.mvr_pistol_phase = 0;
        }
        return TRUE;
    }
    if (gun.mvr_pistol_phase == MVR_NO_MAG || vlen(delta + v_up*2) >= 3) return FALSE;
    if (chamber) {
        if (gun.pistol_ammo_count >= 11) return FALSE;
        if (load) gun.pistol_ammo_count++;
    } else {
        if (gun.mvr_seated_rounds >= 10) return FALSE;
        if (load) {
            gun.mvr_seated_rounds++;
            gun.mvr_pistol_phase = MVR_NEEDS_SLIDE;
        }
    }
    return TRUE;
}

void(float off, entity gun, float free) MVR_PistolRoundHand =
{
    vector palm = off ? self.offhandpos : self.handpos;
    float grip = off ? 2 : 8;
    entity round = self.mvr_pistol_round[off];
    if (gun && !MVR_ReloadReady(!off)) gun = world;
    if (!round) {
        if (free && !(self.mvr_holster_used & (off ? 1 : 2)) &&
            (self.vrbits0 & grip) && !(self.vrbits0 & (grip*2))) {
            round = MVR_ClosestLooseRound(palm, "mvr_live_pistol");
            if (round && !round.fg_state) MVR_HoldPistolRound(off, round);
        }
        return;
    }

    setorigin(round, palm);
    round.angles = off ? self.offhandrot : self.handrot;
    round.angles_x = -round.angles_x;
    if (free && (self.vrbits0 & grip)) {
        if (gun && (off ? self.offhand_hotspot : self.mainhand_hotspot) != 12) {
            makevectors(MVR_ReloadAngles(!off));
            vector hover_delta = palm - MVR_ReloadOrigin(!off);
            if (MVR_ReturnPistolRound(gun, hover_delta, FALSE)) MVR_LoadHover(off);
        }
        return;
    }
    self.mvr_pistol_round[off] = world;

    if (free) {
        float hotspot = off ? self.offhand_hotspot : self.mainhand_hotspot;
        if (hotspot == 12) {
            self.mvr_pistol_reserve++;
            MVR_AmmoPouchSound();
            remove(round);
            return;
        }
        if (gun) {
            makevectors(MVR_ReloadAngles(!off));
            vector delta = palm - MVR_ReloadOrigin(!off);
            if (MVR_ReturnPistolRound(gun, delta, TRUE)) {
                if (off) self.currentammo = gun.pistol_ammo_count;
                sound(self, CHAN_ITEM, "pistol/deadlock_reload.wav", 0.35, ATTN_NORM);
                remove(round);
                return;
            }
        }
    }
    MVR_DropPistolRound(round, off ? self.offhandvel : self.handvel);
}

void(entity gun) MVR_ClearPistolSlide =
{
    if (gun.mvr_slide_back) MVR_FeedPistol(gun);
    gun.mvr_slide_grab = gun.mvr_slide_back = gun.mvr_slide_travel = 0;
}

void() MVR_ClearHand =
{
    for (float off = 0; off < 2; off++) {
        if (!self.mvr_pistol_round[off]) continue;
        MVR_DropPistolRound(self.mvr_pistol_round[off], '0 0 0');
        self.mvr_pistol_round[off] = world;
    }
    if (self.mvr_mag) remove(self.mvr_mag);
    self.mvr_mag = world;
    self.mvr_mag_off = 0;
    MVR_ClearPistolSlide(self);
    if (self.mvr_offweapon && self.mvr_offweapon.weapon == IT_SHOTGUN)
        MVR_ClearPistolSlide(self.mvr_offweapon);
}

void() MVR_ResetPistol =
{
    MVR_ClearHand();
    self.mvr_pistol_phase = self.mvr_eject_down = self.mvr_slide_down = 0;
    self.mvr_pistol_offpressed = 0;
    self.mvr_pistol_reserve = 0;
}

void(float off) MVR_GrabWeapon =
{
    entity player = self;
    entity item = world;
    entity closest = world;
    float reach = 18;
    vector palm = off ? self.offhandpos : self.handpos;
    for (item = findradius(palm, 32); item; item = item.chain) {
        if (item.items != IT_SHOTGUN && item.items != IT_LIGHTNING) continue;
        if (item.items == IT_SHOTGUN && !off &&
            ((self.weapon && self.weapon != IT_NO_WEAPON) || (self.items & IT_SHOTGUN))) continue;
        if (item.touch != weapon_touch || item.solid != SOLID_TRIGGER) continue;
        vector center = item.items == IT_SHOTGUN ? modelcentre(item) : item.origin;
        float distance = vlen(center - palm);
        if (distance < reach && MVR_TraceGrabPoint(palm, center, FALSE)) {
            reach = distance;
            closest = item;
        }
    }
    if (!closest) return;
    float id = closest.items;
    entity saved_other = other;
    player.mvr_grabbing_weapon = TRUE;
    player.mvr_grabbing_offhand = off;
    self = closest;
    other = player;
    weapon_touch();
    self = player;
    other = saved_other;
    player.mvr_grabbing_weapon = player.mvr_grabbing_offhand = FALSE;
    if (off) {
        if (self.weapon2 == id) self.mvr_gripped_off = id;
        return;
    }
    if (player.items & id) W_ChangeWeapon(id, FALSE);
    if (self.weapon == id) self.mvr_gripped_main = id;
}

entity(vector palm) MVR_NearbyPistolMag =
{
    float reach = 12;
    entity best = world;
    for (entity loose = world; (loose = find(loose, classname, "mvr_loose_pistolmag"));) {
        float dist = vlen(loose.origin - palm);
        if (!loose.fg_state && dist < reach && MVR_TraceGrabPoint(palm, loose.origin, TRUE)) {
            best = loose;
            reach = dist;
        }
    }
    if (best) best.wait = 1;
    return best;
}

void(float off, entity gun, float helper_free) MVR_PistolHand =
{
    if (gun && !MVR_ReloadReady(off)) return;
    vector pos = MVR_ReloadOrigin(off);
    vector rot = MVR_ReloadAngles(off);
    float mirrored = MVR_ReloadMirrored(off);
    vector support = off ? self.handpos : self.offhandpos;
    float grip = off ? 8 : 2;
    float grasp = self.vrbits0 & grip;
    float hotspot = off ? self.mainhand_hotspot : self.offhand_hotspot;
    float trigger = off ? self.button0 : self.button3;
    float pressed = trigger && !gun.mvr_slide_down;
    if (gun) gun.mvr_slide_down = trigger;
    float eject = !!(self.vrbits0 & MVR_SecondaryMask(off));
    float eject_pressed = eject && !gun.mvr_eject_down;
    if (gun) gun.mvr_eject_down = eject;

    makevectors(rot);
    vector delta = support - pos;
    if (gun && eject_pressed && gun.mvr_pistol_phase != MVR_NO_MAG) {
        float chamber = MVR_PistolHasRound(gun);
        float rounds = gun.mvr_pistol_phase == MVR_NEEDS_SLIDE ? gun.mvr_seated_rounds : gun.pistol_ammo_count - chamber;
        entity ejected = spawn();
        setmodel(ejected, "progs/pistol_mag.mdl");
        ejected.count = rounds;
        if (helper_free && !self.mvr_mag && grasp && vlen(delta) < 7 && rounds > 0) {
            ejected.wait = 1;
            MVR_HoldPistolMag(ejected, off);
        } else {
            setorigin(ejected, pos - v_up * 3);
            ejected.angles = rot;
            ejected.angles_x = -rot_x;
            MVR_DropPistolMag(ejected, (off ? self.offhandvel : self.handvel) - v_up * 30,
                off ? self.offhandavel : self.handavel);
        }
        gun.mvr_pistol_phase = MVR_NO_MAG;
        gun.pistol_ammo_count = chamber;
        gun.mvr_seated_rounds = 0;
        if (!off) self.currentammo = chamber;
        MVR_ClearPistolSlide(gun);
        return;
    }

    if (gun && (!helper_free || grasp || vlen(delta) > 14)) {
        if (gun.mvr_slide_back) MVR_FeedPistol(gun);
        gun.mvr_slide_grab = gun.mvr_slide_back = FALSE;
    }
    // A released slide returns under spring tension.
    if (gun && !gun.mvr_slide_grab)
        gun.mvr_slide_travel = max(0, gun.mvr_slide_travel - frametime * 18);
    if (!helper_free) return;

    if (self.mvr_mag) {
        if (self.mvr_mag_off != off) return;
        vector from_well = delta + v_up * (3*0.38);
        MVR_PositionPistolMag(off);
        if (vlen(delta) > 8) self.mvr_mag.wait = 0;
        float eligible = gun && !self.mvr_mag.wait && !eject && gun.mvr_pistol_phase == MVR_NO_MAG && grasp;
        float distance = vlen(from_well);
        if (eligible && distance < 8) MVR_LoadHover(!off);
        if (eligible && distance < 7) {
            gun.mvr_seated_rounds = self.mvr_mag.count;
            remove(self.mvr_mag);
            self.mvr_mag = world;
            if (MVR_PistolHasRound(gun)) {
                gun.pistol_ammo_count += gun.mvr_seated_rounds;
                gun.mvr_seated_rounds = gun.mvr_pistol_phase = 0;
                if (!off) self.currentammo = gun.pistol_ammo_count;
            } else gun.mvr_pistol_phase = MVR_NEEDS_SLIDE;
            sound(self, CHAN_ITEM, "pistol/deadlock_reload.wav", 0.7, ATTN_NORM);
        } else if (!grasp) {
            if (hotspot == 12) {
                self.mvr_pistol_reserve += self.mvr_mag.count;
                MVR_AmmoPouchSound();
                remove(self.mvr_mag);
            } else {
                MVR_DropPistolMag(self.mvr_mag, off ? self.handvel : self.offhandvel,
                    off ? self.handavel : self.offhandavel);
            }
            self.mvr_mag = world;
        }
        return;
    }

    if (grasp && !(self.vrbits0 & (grip*2))) {
        entity mag = world;
        if (hotspot == 12) {
            if (!gun) return;
            if (self.mvr_pistol_reserve <= 0 && cvar("mvr_limited_pistol_ammo")) return;
            mag = spawn();
            setmodel(mag, "progs/pistol_mag.mdl");
            mag.count = self.mvr_pistol_reserve > 0 ? min(10, self.mvr_pistol_reserve) : 10;
            self.mvr_pistol_reserve = max(0, self.mvr_pistol_reserve - mag.count);
        } else {
            mag = MVR_NearbyPistolMag(support);
        }
        if (mag) MVR_HoldPistolMag(mag, off);
        return;
    }

    if (!gun) return;
    float along = delta * v_forward;
    if (!grasp && pressed && vlen(delta - v_up * (4*0.38)) < 6) {
        gun.mvr_slide_grab = TRUE;
        gun.mvr_slide_back = FALSE;
        gun.mvr_slide_start = along + gun.mvr_slide_travel;
        if (off) gun.mvr_pistol_anim_end = 0;
        else {
            self.weaponframe = 0;
            self.think = SUB_Null;
        }
    }
    if (!gun.mvr_slide_grab) return;

    gun.mvr_slide_travel = min(3*0.38, max(0, gun.mvr_slide_start - along));
    if (gun.mvr_slide_travel >= 3*0.38 && !gun.mvr_slide_back) {
        gun.mvr_slide_back = TRUE;
        if (MVR_PistolHasRound(gun)) {
            vector port = pos + v_forward*1.65 + v_up*4 + v_right*(mirrored ? -0.8 : 0.8);
            traceline(pos, port, TRUE, self);
            entity round = spawn();
            setmodel(round, "progs/mvr_pistol_round.mdl");
            setsize(round, '-0.45 -0.25 -0.25', '0.45 0.25 0.25');
            setorigin(round, trace_endpos);
            round.angles = [-rot_x, rot_y, rot_z];
            MVR_DropPistolRound(round, (off ? self.offhandvel : self.handvel) +
                v_up*65 + v_right*(mirrored ? -48 : 48));
            if (gun.mvr_pistol_phase != MVR_NO_MAG) {
                gun.mvr_seated_rounds = gun.pistol_ammo_count - 1;
                gun.mvr_pistol_phase = MVR_NEEDS_SLIDE;
            }
            gun.pistol_ammo_count = 0;
            if (!off) self.currentammo = gun.mvr_seated_rounds;
        }
        sound(self, CHAN_ITEM, "vr/bolt_pull.wav", 0.8, ATTN_NORM);
    }
    if (gun.mvr_slide_travel == 0 && gun.mvr_slide_back) {
        MVR_FeedPistol(gun);
        gun.mvr_slide_back = FALSE;
    }
    if (!trigger) {
        if (gun.mvr_slide_back) MVR_FeedPistol(gun);
        if (gun.mvr_slide_travel > 0.05)
            sound(self, CHAN_ITEM, "vr/bolt_release.wav", 0.9, ATTN_NORM);
        gun.mvr_slide_grab = gun.mvr_slide_back = FALSE;
    }
}

void() MVR_PistolFrame =
{
    if (!self.mvr_received_pistol_ammo && ((self.items & IT_SHOTGUN) ||
        self.weapon == IT_SHOTGUN || self.weapon2 == IT_SHOTGUN) && cvar("mvr_limited_pistol_ammo")) {
        entity first = self;
        if (self.weapon2 == IT_SHOTGUN && !(self.items & IT_SHOTGUN)) first = self.mvr_offweapon;
        self.mvr_pistol_reserve += 100 - first.pistol_ammo_count - first.mvr_seated_rounds;
        self.mvr_received_pistol_ammo = TRUE;
    }
    if (!(self.vrbits0 & MVR_TRACKED)) {
        MVR_ClearHand();
        return;
    }

    float right_busy = (self.vrbits0 & 262144) || self.nail_mag ||
        (self.knight_part && self.knight_active < 0) || MVR_SupportHoldingPart(FALSE);
    float left_busy = (self.vrbits0 & 131072) || self.nail_mag ||
        (self.knight_part && self.knight_active > 0) || MVR_SupportHoldingPart(TRUE);
    if (!(self.mvr_holster_used & 2) && !self.nail_main && !right_busy &&
        !(self.mvr_mag && self.mvr_mag_off) && !self.mvr_pistol_round[0] && (self.vrbits0 & 8) && !(self.vrbits0 & 16))
        MVR_GrabWeapon(FALSE);
    if (!(self.mvr_holster_used & 1) && !self.weapon2 && !self.mvr_mag && !left_busy && !self.mvr_pistol_round[1] &&
        (self.vrbits0 & 2) && !(self.vrbits0 & 4))
        MVR_GrabWeapon(TRUE);

    entity left = self.mvr_offweapon;
    if (left && left.weapon != IT_SHOTGUN) left = world;
    float right = self.weapon == IT_SHOTGUN;
    float right_free = (!self.weapon || self.weapon == IT_NO_WEAPON) && !right_busy;
    float left_free = !self.weapon2 && !left_busy;

    if (self.mvr_mag && (self.mvr_mag_off ? !right_free : !left_free)) {
        float off = self.mvr_mag_off;
        MVR_DropPistolMag(self.mvr_mag, off ? self.handvel : self.offhandvel,
            off ? self.handavel : self.offhandavel);
        self.mvr_mag = world;
    }

    MVR_PistolRoundHand(FALSE, left, right_free && !(self.mvr_mag && self.mvr_mag_off));
    MVR_PistolRoundHand(TRUE, right ? self : world, left_free && !(self.mvr_mag && !self.mvr_mag_off));
    if (right) {
        self.weaponmodel = "progs/v_mvrpistol.mdl";
        MVR_PistolHand(FALSE, self, left_free && !self.mvr_pistol_round[1]);
    } else {
        MVR_ClearPistolSlide(self);
        self.mvr_eject_down = !!(self.vrbits0 & 1048576);
        self.mvr_slide_down = self.button3;
        if (left_free && !self.mvr_pistol_round[1] && !(self.mvr_holster_used & 1))
            MVR_PistolHand(FALSE, world, TRUE);
    }
    if (left) {
        MVR_PistolHand(TRUE, left, right_free && !self.mvr_pistol_round[0]);
        float elapsed = time - (left.mvr_pistol_anim_end - 0.5);
        self.weaponframe2 = left.mvr_pistol_anim_end > time ? min(30, 11 + floor(elapsed * 40)) : 0;
    } else if (right_free && !self.mvr_pistol_round[0] && !(self.mvr_holster_used & 2)) {
        MVR_PistolHand(TRUE, world, TRUE);
    }
}

void() MVR_FireOffPistol =
{
    float pressed = self.button3 && !self.mvr_pistol_offpressed;
    self.mvr_pistol_offpressed = self.button3;
    entity gun = self.mvr_offweapon;
    if (!(self.vrbits0 & MVR_TRACKED) || MVR_Carrying(TRUE) || !pressed || !gun || gun.weapon != IT_SHOTGUN ||
        self.animcontroller.owner != self || (self.customflags & CFL_WEAPONLOCK) ||
        gun.mvr_slide_grab || gun.mvr_slide_travel > 0) return;
    if (!MVR_PistolHasRound(gun)) {
        MVR_DryFire(TRUE);
        return;
    }
    if (time < gun.attack_finished) return;

    gun.pistol_ammo_count--;
    gun.attack_finished = time + 0.3;
    gun.mvr_pistol_anim_end = time + 0.5;
    self.weaponframe2 = 11;
    self.show_hostile = time + 1;
    SuperDamageSound();
    W_FirePistol(TRUE);
    PistolAmmoAlert(gun.pistol_ammo_count);
}
