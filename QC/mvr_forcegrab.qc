// Player field names are also read by the engine's per-hand beam renderer.
.entity mainhand_fgtarget, offhand_fgtarget;
.float mainhand_fglocked, offhand_fglocked;
.entity mainhand_fgpulled, offhand_fgpulled;
.entity fg_player;
.float fg_hand, fg_state;
.float mvr_fg_rearm[2], mvr_fg_griptime[2];
.float mvr_fg_gravity;
.vector mvr_fg_origin, mvr_fg_point;
.float mvr_fg_rigid, mvr_fg_move, mvr_fg_elapsed, mvr_fg_duration;

vector(entity item) MVR_PullCenter =
{
    if (MVR_IsLooseWeapon(item) || item.touch == weapon_touch) return modelcentre(item);
    return BoundsCenter(item);
}

float(entity item) MVR_IsLooseAmmoMag =
{
    return item.classname == "mvr_loose_pistolmag" || item.classname == "mvr_loose_nailmag";
}

float(vector palm, entity item) MVR_TracePullTarget =
{
    return MVR_TraceGrabPoint(palm, MVR_PullCenter(item),
        MVR_IsLooseWeapon(item) || MVR_IsLooseAmmoMag(item));
}

float(entity item, float off) MVR_Pullable =
{
    if (!item || !item.modelindex || item.solid != SOLID_TRIGGER) return FALSE;
    if (item.classname == "mvr_live_pistol") return !self.mvr_pistol_round[off];
    if (item.classname == "mvr_loose_pistolmag")
        return !self.mvr_mag && (off ? self.weapon == IT_SHOTGUN :
            self.mvr_offweapon && self.mvr_offweapon.weapon == IT_SHOTGUN);
    if (item.classname == "mvr_loose_nailmag") {
        entity gun = MVR_NailMagGun(off);
        return !self.nail_mag && gun && gun.spiker == item.spiker;
    }
    if (item.classname == "mvr_knight_mag") return KnightCanHoldMag(item,off);
    if (item.classname == "mvr_live_flak") return MVR_CanCatchFlakShell(off);
    if (MVR_IsLooseWeapon(item)) return MVR_CanPickUpLooseWeapon(off, item);
    return (item.flags & FL_ITEM) && item.touch && item.touch != SUB_Null;
}

void(float off) MVR_EndPull =
{
    entity item = off ? self.offhand_fgpulled : self.mainhand_fgpulled;
    if (item && item.fg_player == self && item.fg_hand == 1-off && item.fg_state) {
        item.fg_state = 0;
        item.fg_player = world;
        item.movetype = (item.classname == "mvr_live_flak" || item.classname == "mvr_live_pistol") ?
            item.mvr_fg_move : MOVETYPE_TOSS;
        item.vr_rigid = item.mvr_fg_rigid;
        item.solid = SOLID_TRIGGER;
        item.flags &~= FL_ONGROUND;
        setorigin(item, item.origin);
    }
    if (off) {
        self.offhand_fgtarget = self.offhand_fgpulled = world;
        self.offhand_fglocked = FALSE;
    } else {
        self.mainhand_fgtarget = self.mainhand_fgpulled = world;
        self.mainhand_fglocked = FALSE;
    }
}

float(float off, vector delta) MVR_PullFlick =
{
    vector back = -delta;
    back_z = 0;
    vector pull = normalize(normalize(back) + '0 0 1');
    vector velocity = off ? self.offhandvel : self.handvel;
    if (velocity * pull >= cvar("vr_forcegrab_flick_speed")) return TRUE;
    makevectors(off ? self.offhandrot : self.handrot);
    vector spin = off ? self.offhandavel : self.handavel;
    vector tip;
    tip_x = spin_y*v_forward_z - spin_z*v_forward_y;
    tip_y = spin_z*v_forward_x - spin_x*v_forward_z;
    tip_z = spin_x*v_forward_y - spin_y*v_forward_x;
    return tip * pull * 57.29578 >= cvar("vr_forcegrab_flick_turn");
}

entity(float off, vector palm, float reach) MVR_FindPullTarget =
{
    makevectors(off ? self.offhandrot : self.handrot);
    vector aim = v_forward;
    makevectors('0 1 0' * max(1, min(80, cvar("vr_forcegrab_cone"))));
    float slope = v_forward_y / v_forward_x;
    float best = 0;
    entity target = world;
    // Allow for visible models offset from the collision box used by findradius.
    for (entity item = findradius(palm, reach + 40); item; item = item.chain) {
        if (!MVR_Pullable(item, off)) continue;
        vector point = MVR_PullCenter(item);
        vector offset = point - palm;
        float distance = vlen(offset);
        if (distance < 12 || distance > reach) continue;
        float along = offset * aim;
        if (along <= 0) continue;
        float alignment = along / distance;
        // Give the whole pickup a target area around its center, especially close up.
        if (alignment <= best || vlen(offset - aim * along) > along * slope + 16) continue;
        if (!MVR_TracePullTarget(palm, item)) continue;
        best = alignment;
        target = item;
    }
    return target;
}

void(float off) MVR_ForceHand =
{
    float grip = off ? 2 : 8;
    if ((self.vrbits0 & grip) && !(self.vrbits0 & (grip*2))) self.mvr_fg_griptime[off] = time;
    float trigger = off ? self.button3 : self.button0;
    if (!trigger) self.mvr_fg_rearm[off] = FALSE;
    float held = off ? self.weapon2 : self.weapon;
    vector palm = off ? self.offhandpos : self.handpos;

    entity flight = off ? self.offhand_fgpulled : self.mainhand_fgpulled;
    if (!(self.vrbits0 & MVR_TRACKED) || !cvar("vr_forcegrab_mode") ||
        (held && held != IT_NO_WEAPON) || (self.customflags & CFL_WEAPONLOCK) ||
        self.animcontroller.owner != self || (self.vrbits0 & (off ? 131072 : 262144)) ||
        self.knight_mag[off] || self.nail_mag || (self.mvr_mag && off != self.mvr_mag_off) ||
        (off ? self.mvr_slide_grab : (self.mvr_offweapon && self.mvr_offweapon.mvr_slide_grab)) ||
        ((self.knight_part || self.knight_stroke) && self.knight_active && off == (self.knight_active > 0)) ||
        self.mvr_pistol_round[off] || MVR_SupportHoldingPart(off)) {
        MVR_EndPull(off);
        return;
    }
    if (flight) {
        if (flight.fg_player != self || !flight.fg_state || flight.fg_hand != 1-off) {
            MVR_EndPull(off);
            return;
        }
        flight.mvr_fg_elapsed += frametime;
        float remaining = flight.mvr_fg_duration - flight.mvr_fg_elapsed;
        vector grab = MVR_IsLooseWeapon(flight) ? flight.origin : MVR_PullCenter(flight);
        vector toHand = palm - grab;
        float radius = cvar("vr_forcegrab_catch_radius");
        if (flight.fg_state == 2) radius *= 1.5;
        float timely = self.mvr_fg_griptime[off] > 0 &&
            self.mvr_fg_griptime[off] >= time + remaining - cvar("vr_forcegrab_catch_early");
        if (!(self.vrbits0 & grip) || !timely || vlen(toHand) >= radius ||
            remaining < -cvar("vr_forcegrab_catch_late")) {
            if (flight.fg_state == 1 && remaining > 0.001) {
                flight.velocity = toHand / remaining;
                flight.velocity_z += 0.5 * flight.mvr_fg_gravity * remaining;
            } else if (flight.fg_state == 1) {
                flight.fg_state = 2;
                flight.movetype = MOVETYPE_TOSS;
                flight.velocity *= cvar("vr_forcegrab_miss_speed");
                flight.velocity_z = 0;
                flight.avelocity *= 0.5;
            } else if (remaining <= -0.4) MVR_EndPull(off);
            return;
        }
        self.mvr_fg_rearm[off] = !!trigger;
        MVR_EndPull(off);
        if (flight.classname == "mvr_live_pistol") {
            MVR_HoldPistolRound(off, flight);
        } else if (flight.classname == "mvr_loose_pistolmag") {
            if (!MVR_Pullable(flight, off)) return;
            flight.wait = 1;
            MVR_HoldPistolMag(flight, !off);
        } else if (flight.classname == "mvr_loose_nailmag") {
            if (!MVR_Pullable(flight, off)) return;
            MVR_HoldNailMag(flight, MVR_NailMagGun(off), palm);
        } else if (flight.classname == "mvr_knight_mag") {
            if (KnightCanHoldMag(flight,off)) KnightHoldMag(flight,off,FALSE);
        } else if (flight.classname == "mvr_live_flak") {
            if (!MVR_Pullable(flight,off)) return;
            self.flak_shell_pinch = FALSE;
            MVR_HoldFlakShell(flight,palm);
        } else if (MVR_IsLooseWeapon(flight)) {
            if (!MVR_Pullable(flight, off)) return;
            MVR_PickUpLooseWeapon(off, flight);
            if (off) self.mvr_gripped_off = self.weapon2;
            else self.mvr_gripped_main = self.weapon;
        } else if (MVR_Pullable(flight, off)) {
            entity player = self, saved = other;
            self.mvr_grabbing_weapon = TRUE;
            self.mvr_grabbing_offhand = off;
            self = flight;
            other = player;
            self.touch();
            self = player;
            other = saved;
            self.mvr_grabbing_weapon = FALSE;
            self.mvr_grabbing_offhand = FALSE;
            if (off) self.mvr_gripped_off = self.weapon2;
            else self.mvr_gripped_main = self.weapon;
        }
        return;
    }
    if (self.mvr_fg_rearm[off] || (self.mvr_holster_used & (off ? 1 : 2))) {
        MVR_EndPull(off);
        return;
    }
    float reach = cvar("vr_forcegrab_distance");
    entity item = off ? self.offhand_fgtarget : self.mainhand_fgtarget;
    if (!trigger || !MVR_Pullable(item, off) ||
        vlen(MVR_PullCenter(item) - palm) > reach + 24 ||
        !MVR_TracePullTarget(palm, item))
        item = MVR_FindPullTarget(off, palm, reach);

    if (off) {
        self.offhand_fgtarget = item;
        self.offhand_fglocked = !!(item && trigger);
    } else {
        self.mainhand_fgtarget = item;
        self.mainhand_fglocked = !!(item && trigger);
    }
    if (!item || !trigger) return;

    if (!MVR_TracePullTarget(palm, item)) return;
    vector point = trace_endpos;
    vector delta = point - palm;
    if (!MVR_PullFlick(off, delta)) return;
    self.mvr_fg_rearm[off] = TRUE;
    item.fg_player = self;
    item.fg_hand = 1-off;
    item.fg_state = 1;
    item.mvr_fg_move = item.movetype;
    item.mvr_fg_rigid = item.vr_rigid;
    item.vr_rigid = FALSE;
    item.mvr_fg_origin = item.origin;
    item.mvr_fg_point = point - item.origin;
    item.mvr_fg_elapsed = 0;
    item.mvr_fg_duration = max(0.08, cvar("vr_forcegrab_time") + vlen(delta) / max(1, cvar("vr_forcegrab_speed")));
    float arc = cvar("vr_forcegrab_arc") * vlen(delta);
    vector mid = (point + palm) * 0.5;
    traceline(mid, mid + '0 0 1' * (arc + 8), TRUE, item);
    arc = max(0, (arc + 8) * trace_fraction - 8);
    float duration = item.mvr_fg_duration;
    if (MVR_IsLooseAmmoMag(item) && item.nextthink > 0)
        item.nextthink = max(item.nextthink, time + duration + 0.4);
    item.mvr_fg_gravity = 8 * arc / (duration * duration);
    vector launchPoint = MVR_IsLooseWeapon(item) ? item.origin : point;
    item.velocity = (palm - launchPoint) / duration;
    item.velocity_z += 0.5 * item.mvr_fg_gravity * duration;
    item.avelocity_x = crandom() * 60;
    item.avelocity_y = crandom() * 180;
    item.avelocity_z = crandom() * 60;
    item.vr_spin = '0 0 0';
    item.flags &~= FL_ONGROUND;
    item.movetype = MOVETYPE_NOCLIP;
    item.solid = SOLID_NOT;
    setorigin(item, item.origin);
    if (off) self.offhand_fgpulled = item;
    else self.mainhand_fgpulled = item;
}
