// Chamber states: 0 empty, 1 live, 2 spent. Tube and rack exclude the chamber.
.float flak_tube, flak_chamber, flak_rack, flak_trigger, flak_stroke, flak_open, flak_start;
.float flak_shell_pinch;
.float flak_pump_ready, flak_manual_pump;
.entity flak_held;
.float flak_held_main;

entity(vector pos, string ammo_class) MVR_ClosestLooseRound =
{
    entity candidate = world, shell = world;
    float closest = 5;
    while ((candidate = find(candidate, classname, ammo_class))) {
        if (candidate.solid != SOLID_TRIGGER) continue;
        float distance = vlen(candidate.origin - pos);
        if (distance < closest) {
            closest = distance;
            shell = candidate;
        }
    }
    return shell;
}

entity(vector pos, vector vel, float live) MVR_LooseShell =
{
    entity shell = spawn();
    shell.classname = live ? "mvr_live_flak" : "mvr_spent_flak";
    setmodel(shell, "progs/mvr_flakshell.mdl");
    setsize(shell, '-1 -1 -1', '1 1 1');
    setorigin(shell, pos);
    shell.movetype = MOVETYPE_BOUNCE;
    shell.solid = SOLID_TRIGGER;
    shell.velocity = vel;
    shell.avelocity = '150 100 270';
    if (!live) {
        shell.think = SUB_Remove;
        shell.nextthink = time + 4;
    }
    return shell;
}

void() MVR_DropFlakShell =
{
    if (!self.flak_held) return;
    self.flak_held.classname = "mvr_live_flak";
    self.flak_held.movetype = MOVETYPE_BOUNCE;
    self.flak_held.solid = SOLID_TRIGGER;
    self.flak_held = world;
    self.flak_shell_pinch = FALSE;
}

void() MVR_ResetFlak =
{
    MVR_DropFlakShell();
    self.flak_rack = self.flak_tube = self.flak_chamber = 0;
    self.flak_stroke = self.flak_open = self.flak_trigger = self.flak_pump_ready = 0;
}

void(entity shell, float main, vector palm, vector wrist) MVR_PlaceFlakShell =
{
    self.flak_held_main = main;
    makevectors(wrist);
    // Approximate the grip for remote observers. The local view uses its measured hand rig.
    setorigin(shell, palm - 1.17*v_forward - 1.98*v_up + (main ? -0.6 : 0.6)*v_right);
    MVR_SwingHeldAmmo(shell, wrist);
}

void(entity shell, float main, vector palm, vector wrist) MVR_HoldFlakShell =
{
    self.flak_held = shell;
    shell.classname = "mvr_held_flak";
    shell.movetype = MOVETYPE_NONE;
    shell.solid = SOLID_NOT;
    shell.flags &~= FL_ONGROUND;
    shell.velocity = shell.avelocity = '0 0 0';
    shell.mvr_held_ammo_forward = '0 0 0';
    MVR_PlaceFlakShell(shell, main, palm, wrist);
}

float(float off) MVR_CanCatchFlakShell =
{
    if (self.flak_held || self.flak_stroke) return FALSE;
    if (!off) return self.mvr_offweapon && self.mvr_offweapon.weapon == IT_SUPER_SHOTGUN;
    return self.weapon == IT_SUPER_SHOTGUN && !MVR_GunSupportBusy();
}

void() MVR_FlakFrame =
{
    float trigger = self.button3;
    float trigger_pressed = trigger && !self.flak_trigger;
    float grasp = !!(self.vrbits0 & 2);
    float grasp_pressed = grasp && !(self.vrbits0 & 4);
    self.flak_trigger = trigger;
    if (!(self.vrbits0 & MVR_TRACKED) || self.weapon != IT_SUPER_SHOTGUN || self.health <= 0) {
        MVR_DropFlakShell();
        self.flak_stroke = self.flak_open = self.flak_pump_ready = 0;
        return;
    }
    if (MVR_GunSupportBusy()) {
        MVR_DropFlakShell();
        self.flak_stroke = self.flak_open = self.flak_pump_ready = 0;
        self.weaponframe = self.flak_rack*6;
        self.currentammo = self.flak_tube + (self.flak_chamber == 1);
        return;
    }
    vector handlePos = MVR_ReloadOrigin(self.mvr_using_offhand);
    makevectors(MVR_ReloadAngles(self.mvr_using_offhand));
    if (MVR_ReloadMirrored(self.mvr_using_offhand)) v_right = -v_right;
    vector delta = self.offhandpos - handlePos;
    // The four holders run along the stock. Match the displayed rack, including the lowered model offset.
    float axial_position = delta*v_forward;
    vector rack = v_forward*min(3.24, max(1.15, axial_position)) + v_right*0.97 + v_up*0.57;
    // A hand can approach the upright shells from above or past either end.
    float rack_distance = vlen(delta-rack);
    vector feed = 0.70*(v_forward*7 - v_up);
    float feed_distance = vlen(delta-feed);
    float at_rack = rack_distance < 4 && (feed_distance >= 2.8 || rack_distance < feed_distance);
    vector pump = 0.70*(v_forward*20.3 + v_up*2.3);
    // Two-hand aiming turns the gun as the support hand moves. Measure the
    // stroke by hand separation so that aiming cannot move the pump's home.
    float hand_separation = vlen(delta);
    float holster_used = self.mvr_holster_used & (self.mvr_using_offhand ? 2 : 1);
    float at_pump = grasp && !holster_used && vlen(delta-pump) < 5;
    float needs_pump = self.flak_chamber == 2 || (!self.flak_chamber && self.flak_tube);
    float progress = 0;
    if (!self.flak_held && !self.flak_stroke) {
        if (needs_pump && grasp && !holster_used && (at_pump || self.flak_pump_ready)) {
            if (!self.flak_pump_ready) self.flak_start = hand_separation;
            self.flak_stroke = TRUE;
            self.flak_manual_pump = FALSE;
        } else if (at_pump && trigger && (trigger_pressed || grasp_pressed)) {
            self.flak_start = hand_separation;
            self.flak_stroke = TRUE;
            self.flak_manual_pump = TRUE;
        }
    }
    self.flak_pump_ready = FALSE;

    if (self.flak_held) {
        MVR_PlaceFlakShell(self.flak_held, self.mvr_using_offhand, self.offhandpos, self.offhandrot);
        float holding = self.flak_shell_pinch ? trigger : grasp;
        // Pinch shells out of the stock. Use Trigger to stow a shell carried with Grab.
        float stow = !holding || (!self.flak_shell_pinch && trigger);
        float can_feed = holding && !at_rack && self.flak_tube + (self.flak_chamber == 1) < 8;
        if ((holding && at_rack && self.flak_rack < 4) || (can_feed && feed_distance < 4))
            MVR_LoadHover(!self.mvr_using_offhand);
        float consumed = TRUE;
        if (!holding && self.offhand_hotspot == 12) {
            self.ammo_shells++;
            MVR_AmmoPouchSound();
        } else if (stow && at_rack && self.flak_rack < 4) {
            self.flak_rack++;
            sound(self, CHAN_AUTO, "vr/phys/grab_metal1.wav", 0.65, ATTN_NORM);
        } else if (can_feed && feed_distance < 2.8) {
            self.flak_tube++;
            sound(self, CHAN_AUTO, "vr/reload_mag_in.wav", 0.8, ATTN_NORM);
        } else {
            if (!holding) MVR_DropFlakShell();
            consumed = FALSE;
        }
        if (consumed) {
            remove(self.flak_held);
            self.flak_held = world;
            self.flak_shell_pinch = FALSE;
        }
    } else if (self.flak_stroke) {
        float travel = self.flak_start - hand_separation;
        progress = min(1,max(0,travel/(3.3*0.70)));
        vector across = delta - pump - v_forward*((delta - pump)*v_forward);
        if (!grasp || holster_used || (self.flak_manual_pump && !trigger) || vlen(across) > 6) {
            self.flak_stroke = self.flak_open = 0;
            progress = 0;
        } else if (!self.flak_open && progress >= 1) {
            self.flak_open = 1;
            if (self.flak_chamber)
                MVR_LooseShell(handlePos+0.70*(v_forward*9.3+v_right*1+v_up*4.1), v_up*70+v_right*45, self.flak_chamber == 1);
            self.flak_chamber = 0;
        } else if (self.flak_open && progress < .15) {
            if (self.flak_tube) {
                self.flak_tube--;
                self.flak_chamber = 1;
            }
            sound(self, CHAN_ITEM, "flak/pump_reload.wav", .7, ATTN_NORM);
            self.flak_open = self.flak_stroke = 0;
            progress = 0;
            self.flak_pump_ready = at_pump;
            if (at_pump) self.flak_start = hand_separation;
        }
    } else {
        entity shell = world;
        if (trigger_pressed && !grasp && at_rack && self.flak_rack) {
            self.flak_rack--;
            shell = MVR_LooseShell(self.offhandpos,'0 0 0',1);
            self.flak_shell_pinch = TRUE;
        } else if (grasp_pressed && !holster_used) {
            if (self.offhand_hotspot == 12 && self.ammo_shells > 0) {
                self.ammo_shells--;
                MVR_AmmoPouchSound();
                shell = MVR_LooseShell(self.offhandpos,'0 0 0',1);
            } else shell = MVR_ClosestLooseRound(self.offhandpos, "mvr_live_flak");
        }
        if (shell) {
            MVR_HoldFlakShell(shell, self.mvr_using_offhand, self.offhandpos, self.offhandrot);
        } else if (at_pump) {
            // Remember the grip position so motion on the first post-shot frame counts.
            self.flak_start = hand_separation;
            self.flak_pump_ready = TRUE;
        }
    }
    self.weaponframe = self.flak_rack*6 + floor(progress*5+.5);
    self.currentammo = self.flak_tube + (self.flak_chamber == 1);
}


