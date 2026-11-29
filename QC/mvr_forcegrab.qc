// Player field names are also read by the engine's per-hand beam renderer.
.entity mainhand_fgtarget, offhand_fgtarget;
.float mainhand_fglocked, offhand_fglocked;
.entity mainhand_fgpulled, offhand_fgpulled;
.entity fg_player;
.float fg_hand, fg_state;
.vector mvr_fg_anchor[2], mvr_fg_direction[2];
.vector mvr_fg_origin;
.float mvr_fg_rigid, mvr_fg_move, mvr_fg_elapsed, mvr_fg_duration;

float(entity item, float off) MVR_Pullable =
{
    if (!item || !item.modelindex || item.solid != SOLID_TRIGGER) return FALSE;
    if (item.classname == "mvr_loose_nailgun") return TRUE;
    if (item.classname == "mvr_loose_weapon")
        return !MVR_WeaponStored(item.weapon) && !(off && self.weapon == item.weapon);
    return (item.flags & FL_ITEM) && item.touch && item.touch != SUB_Null;
}

void(float off) MVR_EndPull =
{
    entity item = off ? self.offhand_fgpulled : self.mainhand_fgpulled;
    if (item && item.fg_player == self && item.fg_hand == 1-off && item.fg_state) {
        item.fg_state = 0;
        item.fg_player = world;
        item.movetype = item.mvr_fg_move;
        item.vr_rigid = item.mvr_fg_rigid;
        item.solid = SOLID_TRIGGER;
        setorigin(item, item.mvr_fg_origin);
    }
    if (off) {
        self.offhand_fgtarget = self.offhand_fgpulled = world;
        self.offhand_fglocked = FALSE;
    } else {
        self.mainhand_fgtarget = self.mainhand_fgpulled = world;
        self.mainhand_fglocked = FALSE;
    }
}

void(float off) MVR_ForceHand =
{
    float grip = off ? 2 : 8;
    float down = self.vrbits0 & grip;
    float prev = self.vrbits0 & (grip*2);
    float held = off ? self.weapon2 : self.weapon;
    vector palm = off ? self.offhandpos : self.handpos;
    entity item = off ? self.offhand_fgtarget : self.mainhand_fgtarget;
    float locked = off ? self.offhand_fglocked : self.mainhand_fglocked;
    entity flight = off ? self.offhand_fgpulled : self.mainhand_fgpulled;
    float hotspot = off ? self.offhand_hotspot : self.mainhand_hotspot;
    if (!(self.vrbits0 & MVR_TRACKED) || !cvar("vr_forcegrab_mode") ||
        (held && held != IT_NO_WEAPON) || (self.customflags & CFL_WEAPONLOCK) ||
        self.animcontroller.owner != self || (self.vrbits0 & (off ? 131072 : 262144)) ||
        self.nail_mag || (off && (self.mvr_mag || self.knight_part || self.flak_held ||
        self.rebar_bundle || self.mmml_held || self.gren_held))) {
        MVR_EndPull(off);
        return;
    }
    if (flight) {
        if (!down || flight.fg_player != self || !flight.fg_state || flight.fg_hand != 1-off) {
            MVR_EndPull(off);
            return;
        }
        flight.mvr_fg_elapsed += frametime;
        float t = min(1, flight.mvr_fg_elapsed / flight.mvr_fg_duration);
        vector destination = palm - (flight.mins + flight.maxs)*0.5;
        vector nextpos = flight.mvr_fg_origin*(1-t) + destination*t;
        vector center = (flight.mins + flight.maxs)*0.5;
        traceline(flight.origin+center, nextpos+center, TRUE, self);
        if (trace_startsolid || trace_fraction < 1) { MVR_EndPull(off); return; }
        setorigin(flight,nextpos);
        if (t < 1) return;
        MVR_EndPull(off);
        if (flight.classname == "mvr_loose_weapon" || flight.classname == "mvr_loose_nailgun") {
            if (!MVR_Pullable(flight, off)) return;
            flight.owner = self;
            flight.vr_rigid = FALSE;
            flight.flags &~= FL_ONGROUND;
            flight.velocity = flight.avelocity = '0 0 0';
            flight.solid = SOLID_NOT;
            flight.movetype = MOVETYPE_NONE;
            flight.model = string_null;
            flight.modelindex = 0;
            flight.classname = "mvr_carried_weapon";
            if (flight.weapon == IT_NAILGUN) flight.weaponmodel = MVR_NailModel(flight);
            MVR_SetGunOwned(self, flight.weapon, TRUE);
            MVR_MoveGunLoad(flight.weapon, flight, self);
            MVR_HolsterEquip(off, flight);
        } else if (MVR_Pullable(flight, off)) {
            entity player = self, saved = other;
            self.mvr_grabbing_weapon = TRUE;
            self = flight;
            other = player;
            self.touch();
            self = player;
            other = saved;
            self.mvr_grabbing_weapon = FALSE;
        }
        return;
    }
    float reach = cvar("vr_forcegrab_distance");
    if (locked && down && MVR_Pullable(item,off)) {
        vector delta = BoundsCenter(item)-palm;
        traceline(palm, BoundsCenter(item), TRUE, self);
        if (trace_fraction < 1 || vlen(delta) > reach+24) { MVR_EndPull(off); return; }
        vector motion = palm-self.origin-self.mvr_fg_anchor[off];
        if (motion*self.mvr_fg_direction[off] > -5) return;
        item.fg_player = self;
        item.fg_hand = 1-off;
        item.fg_state = 1;
        item.mvr_fg_move = item.movetype;
        item.mvr_fg_rigid = item.vr_rigid;
        item.vr_rigid = FALSE;
        item.mvr_fg_origin = item.origin;
        item.mvr_fg_elapsed = 0;
        item.mvr_fg_duration = max(0.08,cvar("vr_forcegrab_time")+vlen(delta)/max(1,cvar("vr_forcegrab_speed")));
        item.movetype = MOVETYPE_NONE;
        item.solid = SOLID_NOT;
        setorigin(item,item.origin);
        if (off) self.offhand_fgpulled = item;
        else self.mainhand_fgpulled = item;
        return;
    }
    MVR_EndPull(off);
    if ((down && prev) || hotspot || (self.mvr_holster_used & (off ? 1 : 2))) return;
    makevectors(off ? self.offhandrot : self.handrot);
    vector aim = v_forward;
    makevectors('0 1 0'*max(1,min(80,cvar("vr_forcegrab_cone"))));
    float best = v_forward_x;
    entity target = world;
    for (item = findradius(palm,reach); item; item = item.chain) {
        if (!MVR_Pullable(item, off)) continue;
        vector offset = BoundsCenter(item)-palm;
        if (vlen(offset) < 18) continue;
        float alignment = normalize(offset)*aim;
        if (alignment <= best) continue;
        traceline(palm, BoundsCenter(item), TRUE, self);
        if (trace_fraction < 1 || trace_startsolid) continue;
        best = alignment;
        target = item;
    }
    if (!target) return;
    if (off) { self.offhand_fgtarget = target; self.offhand_fglocked = !!down; }
    else { self.mainhand_fgtarget = target; self.mainhand_fglocked = !!down; }
    if (down) {
        self.mvr_fg_anchor[off] = palm-self.origin;
        self.mvr_fg_direction[off] = normalize(BoundsCenter(target)-palm);
    }
}
