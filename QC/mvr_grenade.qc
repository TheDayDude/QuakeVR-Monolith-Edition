.float gren_loaded, gren_wait_release;
.entity gren_held;
.float gren_held_main;

void() MVR_ReturnGrenade =
{
    if (!self.gren_held) return;
    self.ammo_rockets++;
    remove(self.gren_held);
    self.gren_held = world;
}

vector() MVR_GrenadeSocket =
{
    makevectors(MVR_ReloadAngles(self.mvr_using_offhand));
    return MVR_ReloadOrigin(self.mvr_using_offhand) + 0.60*(10.7*v_forward + 8.1*v_up);
}

void() MVR_PlaceHeldGrenade =
{
    self.gren_held_main = self.mvr_using_offhand;
    makevectors(self.offhandrot);
    float side = self.gren_held_main ? -1 : 1;
    // Approximate the other player's grip in world space. The local view
    // fits the same canister to the measured finger rig.
    setorigin(self.gren_held, self.offhandpos - 1.17*v_forward - 1.98*v_up + side*v_right);
    vector axis = v_up + 0.06*v_forward + 0.1*side*v_right;
    vector palm = side*v_right;
    vector model_angles = vectoangles2(axis);
    makevectors([-model_angles_x, model_angles_y, 0]);
    model_angles_z = vectoyaw2([palm*v_up, palm*v_right, 0]);
    self.gren_held.angles = model_angles;
}

void() MVR_GrenadeFrame =
{
    if (!(self.vrbits0 & MVR_TRACKED) || self.weapon != IT_GRENADE_LAUNCHER || self.health <= 0) {
        MVR_ReturnGrenade();
        return;
    }
    if (!self.button0) self.gren_wait_release = 0;
    if (MVR_GunSupportBusy()) MVR_ReturnGrenade();
    else if (self.gren_held) {
        MVR_PlaceHeldGrenade();
        float distance = vlen(self.offhandpos-MVR_GrenadeSocket());
        if ((self.vrbits0 & 2) && distance < 5.5) MVR_LoadHover(!self.mvr_using_offhand);
        if (distance <= 4) {
            remove(self.gren_held);
            self.gren_held = world;
            self.gren_loaded++;
            self.gren_wait_release = self.button0;
            sound(self,CHAN_ITEM,"grenade/grenade_reload.wav",1,ATTN_NORM);
        } else if (!(self.vrbits0 & 2)) {
            if (self.offhand_hotspot == 12) MVR_AmmoPouchSound();
            MVR_ReturnGrenade();
        }
    } else if (self.gren_loaded < 6 && self.offhand_hotspot == 12 && self.ammo_rockets >= 1 &&
               (self.vrbits0 & 2) && !(self.vrbits0 & 4)) {
        self.ammo_rockets--;
        self.gren_held = spawn();
        setmodel(self.gren_held,"progs/mvr_canister.mdl");
        MVR_PlaceHeldGrenade();
    }
    self.weaponframe = self.gren_loaded;
    self.currentammo = self.gren_loaded;
}
