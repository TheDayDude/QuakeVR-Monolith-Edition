// Point triggers centered in the slipgates. Approach messages use separate brushes.
void() mvr_gate_touch =
{
    if (other.classname != "player" || other.health <= 0 || self.attack_finished > time)
        return;
    self.attack_finished = time + 2;
    if (self.target == "qbj3")
        localcmd("mvr_campaign qbj3\n");
    else if (self.target == "quake")
        localcmd("mvr_campaign quake\n");
    else if (self.target == "tutorial")
        centerprint(other, "Tutorial coming soon\n");
};

void() trigger_mvr_gate =
{
    if (mapname != "mvr_start")
    {
        remove(self);
        return;
    }
    self.movetype = MOVETYPE_NONE;
    self.solid = SOLID_TRIGGER;
    self.touch = mvr_gate_touch;
    setsize(self, '-30 -30 -48', '30 30 48');
    setorigin(self, self.origin);
};

void(string sign_model) mvr_gate_sign =
{
    precache_model_safe(sign_model);
    self.movetype = MOVETYPE_NONE;
    self.solid = SOLID_NOT;
    setmodel(self, sign_model);
    setorigin(self, self.origin);
};

void() mvr_sign_invoker = { mvr_gate_sign("progs/g_invoker.mdl"); };
void() mvr_sign_quad = { mvr_gate_sign("progs/item_quaddama.mdl"); };
void() mvr_sign_pent = { mvr_gate_sign("progs/item_invul.mdl"); };
