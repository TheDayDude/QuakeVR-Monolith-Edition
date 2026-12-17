.float rebar_rounds, rebar_live, rebar_start, rebar_pull, rebar_trigger;
.float rebar_grip_ready, rebar_manual_pull;
.entity rebar_bundle;
.float rebar_recoil_end;

void(float progress) MVR_RebarPose =
{
    if (time < self.rebar_recoil_end) {
        float kick = min(5,max(0,floor(6 - (self.rebar_recoil_end-time)*20)));
        self.weaponframe = 84 + self.rebar_rounds*6 + kick;
    } else {
        self.weaponframe = self.rebar_rounds*12 + self.rebar_live*6 + floor(progress*5+.5);
    }
}

void(float to_pouch) MVR_ReturnRebar =
{
    if (!self.rebar_bundle) return;
    if (self.rebar_bundle.classname == "mvr_loose_rebar" && !to_pouch) {
        self.rebar_bundle.movetype = MOVETYPE_BOUNCE;
        self.rebar_bundle.solid = SOLID_TRIGGER;
        setorigin(self.rebar_bundle, self.rebar_bundle.origin);
    } else {
        self.ammo_nails += 10*self.rebar_bundle.count;
        if (to_pouch) MVR_AmmoPouchSound();
        remove(self.rebar_bundle);
    }
    self.rebar_bundle = world;
}

void(vector pos, vector vel) MVR_EjectRebar =
{
    entity rod = spawn();
    rod.classname = "mvr_loose_rebar";
    rod.count = 1;
    setmodel(rod, "progs/mvr_rebarbundle.mdl");
    setsize(rod, '-1 -1 -1', '1 1 1');
    rod.movetype = MOVETYPE_BOUNCE;
    rod.solid = SOLID_TRIGGER;
    rod.velocity = vel;
    rod.avelocity = '150 100 270';
    setorigin(rod, pos);
}

void() MVR_RebarFrame =
{
    float trigger = self.button3;
    float trigger_pressed = trigger && !self.rebar_trigger;
    float grasp = !!(self.vrbits0 & 2);
    float grasp_pressed = grasp && !(self.vrbits0 & 4);
    self.rebar_trigger = trigger;
    if (!(self.vrbits0 & MVR_TRACKED) || self.weapon != IT_SUPER_NAILGUN ||
        self.health <= 0) {
        self.rebar_pull = self.rebar_grip_ready = 0;
        MVR_ReturnRebar(FALSE);
        return;
    }
    if (MVR_GunSupportBusy()) {
        self.rebar_pull = self.rebar_grip_ready = 0;
        MVR_ReturnRebar(FALSE);
        MVR_RebarPose(0);
        return;
    }
    vector handlePos = MVR_ReloadOrigin(self.mvr_using_offhand);
    makevectors(MVR_ReloadAngles(self.mvr_using_offhand));
    if (MVR_ReloadMirrored(self.mvr_using_offhand)) v_right = -v_right;
    vector delta = self.offhandpos-handlePos;
    vector feed = 0.55*(v_forward*16 + v_right*7 + v_up);
    vector handle = 0.55*(v_forward*19 - v_right*8 - v_up*2);
    float holster_used = self.mvr_holster_used & (self.mvr_using_offhand ? 2 : 1);
    float at_handle = grasp && !holster_used && vlen(delta-handle) < 5;
    float needs_cycle = !self.rebar_live && self.rebar_rounds;
    float axial_position = delta*v_forward;
    float progress = 0;
    if (!self.rebar_bundle && !self.rebar_pull) {
        if (needs_cycle && grasp && !holster_used && (at_handle || self.rebar_grip_ready)) {
            if (!self.rebar_grip_ready) self.rebar_start = axial_position;
            self.rebar_pull = 1;
            self.rebar_manual_pull = FALSE;
        } else if (at_handle && trigger && (trigger_pressed || grasp_pressed)) {
            self.rebar_start = axial_position;
            self.rebar_pull = 1;
            self.rebar_manual_pull = TRUE;
        }
        if (self.rebar_pull) self.rebar_recoil_end = 0;
    }
    self.rebar_grip_ready = FALSE;

    if (self.rebar_bundle) {
        setorigin(self.rebar_bundle,self.offhandpos);
        float loose = self.rebar_bundle.classname == "mvr_loose_rebar";
        float can_load = loose ? self.rebar_rounds < 6 : !self.rebar_rounds && !self.rebar_live;
        float distance = vlen(delta-feed);
        if (grasp && can_load && distance < 5.5) MVR_LoadHover(!self.mvr_using_offhand);
        if (grasp && can_load && distance < 4) {
            self.rebar_rounds += self.rebar_bundle.count;
            remove(self.rebar_bundle);
            self.rebar_bundle = world;
        } else if (!grasp) MVR_ReturnRebar(self.offhand_hotspot == 12);
        else MVR_SwingHeldAmmo(self.rebar_bundle,self.offhandrot);
    } else if (self.rebar_pull) {
        float travel = self.rebar_start - axial_position;
        progress = min(1,max(0,travel/(4*0.55)));
        // Keep the grip while it moves along the rail, checking only the distance across it.
        vector off_rail = delta - handle;
        off_rail -= v_forward*(off_rail*v_forward);
        if (!grasp || holster_used || (self.rebar_manual_pull && !trigger) ||
                vlen(off_rail) > 6) {
            self.rebar_pull = progress = 0;
        } else if (self.rebar_pull == 1 && progress >= 1) {
            self.rebar_pull = 2;
            if (self.rebar_live) {
                MVR_EjectRebar(handlePos + 0.55*(10*v_forward + 5*v_right + 5*v_up),
                    70*v_up + 45*v_right);
                self.rebar_live = 0;
            }
        } else if (self.rebar_pull == 2 && progress < .15) {
            if (self.rebar_rounds) {
                self.rebar_rounds--;
                self.rebar_live = 1;
            }
            sound(self, CHAN_ITEM, "rebar/bow_clank.wav", .6, ATTN_NORM);
            self.rebar_pull = progress = 0;
            self.rebar_grip_ready = at_handle;
            if (at_handle) self.rebar_start = axial_position;
        }
    } else if (grasp_pressed && !holster_used && self.offhand_hotspot == 12 &&
               self.ammo_nails >= 10) {
        self.rebar_bundle = spawn();
        self.rebar_bundle.count = min(6,floor(self.ammo_nails/10));
        self.ammo_nails -= 10*self.rebar_bundle.count;
        setmodel(self.rebar_bundle,"progs/mvr_rebarbundle.mdl");
        self.rebar_bundle.frame = self.rebar_bundle.count-1;
        MVR_SwingHeldAmmo(self.rebar_bundle, self.offhandrot);
        setorigin(self.rebar_bundle,self.offhandpos);
    } else {
        if (grasp_pressed && !holster_used)
            self.rebar_bundle = MVR_ClosestLooseRound(self.offhandpos, "mvr_loose_rebar");
        if (self.rebar_bundle) {
            self.rebar_bundle.movetype = MOVETYPE_NONE;
            self.rebar_bundle.solid = SOLID_NOT;
            self.rebar_bundle.velocity = self.rebar_bundle.avelocity = '0 0 0';
            self.rebar_bundle.mvr_held_ammo_forward = '0 0 0';
            MVR_SwingHeldAmmo(self.rebar_bundle, self.offhandrot);
            setorigin(self.rebar_bundle, self.offhandpos);
        } else if (at_handle) {
            self.rebar_start = axial_position;
            self.rebar_grip_ready = TRUE;
        }
    }
    MVR_RebarPose(progress);
    self.currentammo = self.rebar_rounds+self.rebar_live;
}


