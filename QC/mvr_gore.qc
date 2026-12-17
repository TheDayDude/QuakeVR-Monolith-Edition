// Particle presets 40-42 are decoded by vr_gore.cpp.
void(vector at, vector dir, float preset, float count) particle2 = #0;
float(entity e, vector velocity, float settle) ragdolldecap = #0;
vector(entity e, float part) ragdollcut = #0;
vector(entity e, float upper) modelbounds = #0;
.float vr_headless, vr_gib, vr_prop_mass;
.float mvr_pop_head;
.vector mvr_head_impact;

float(entity e) MVR_BleedsRed =
{
    return (e.flags & FL_MONSTER) && !(e.gibgroup == GIBGROUP_TAR_ALLOWED && e.skin == 1)
        && e.classname != "monster_tarbaby" && e.classname != "monster_spawn";
}

void(vector at, vector dir) MVR_HeadBurst =
{
    for (float piece = 0; piece < 2; piece++)
    {
        vector toss = dir * 120 + Vector(crandom() * 95, crandom() * 95, 55 + random() * 75);
        entity chunk = ThrowGib(piece ? "progs/gibs/gib_gen_3.mdl" : "progs/gibs/gib_gen_2.mdl", toss);
        setorigin(chunk, at);
    }
    particle2(at, dir * 7, 41, 15);
    particle2(at, dir * 7, 1, 20);
    for (float i = 0; i < 4; i++)
        particle2(at, normalize(Vector(crandom(), crandom(), crandom())) * 7, 1, 12);
}

// Only switch to models that the monster's spawn code precaches.
string(string model) MVR_HeadRig =
{
    switch (model)
    {
    case "progs/demon_qbj.mdl": return "rag/progs/demon_qbj.mdl";
    case "progs/dog_qbj.mdl": return "rag/progs/dog_qbj.mdl";
    case "progs/enforcer_qbj_corpse.mdl": return "rag/progs/enforcer_qbj_corpse.mdl";
    case "progs/fish_qbj.mdl": return "rag/progs/fish_qbj.mdl";
    case "progs/hknight_qbj_corpse.mdl": return "rag/progs/hknight_qbj_corpse.mdl";
    case "progs/knight_qbj_corpse.mdl": return "rag/progs/knight_qbj_corpse.mdl";
    case "progs/ogre_qbj_corpse.mdl": return "rag/progs/ogre_qbj_corpse.mdl";
    case "progs/shalrath_qbj.mdl": return "rag/progs/shalrath_qbj.mdl";
    case "progs/shambler_qbj.mdl": return "rag/progs/shambler_qbj.mdl";
    case "progs/soldier_pistol_qbj_corpse.mdl": return "rag/progs/soldier_pistol_qbj_corpse.mdl";
    case "progs/soldier_rocket_qbj_corpse.mdl": return "rag/progs/soldier_rocket_qbj_corpse.mdl";
    case "progs/soldier_shotgun_qbj_corpse.mdl": return "rag/progs/soldier_shotgun_qbj_corpse.mdl";
    case "progs/swarmer_qbj.mdl": return "rag/progs/swarmer_qbj.mdl";
    case "progs/wizard_qbj.mdl": return "rag/progs/wizard_qbj.mdl";
    }
    return "";
}

void() MVR_NeckBleed =
{
    if (time >= self.lifetime_finished || !self.owner.vr_headless || !isragdoll(self.owner))
    {
        remove(self);
        return;
    }
    particle2(ragdollcut(self.owner, 4), ragdollcut(self.owner, 5) * 7, 1, 3);
    self.nextthink = time + 0.1;
}

void() MVR_DeathGore =
{
    if (!MVR_BleedsRed(self) || !self.model || self.health > 0 ||
        self.customflags & (CFL_GIBBED | CFL_PLUNGE) || !cvar("vr_gore")) return;

    particle2(self.origin, '1 0 0' * min(7, self.size_x / 8), 42, 1);
    if (!self.mvr_pop_head) return;
    string rig = MVR_HeadRig(self.model);
    if (!rig) return;

    MVR_CorpseReady(rig);
    vector dir = normalize(self.mvr_head_impact - self.enemy.origin);
    if (!self.vr_corpse || !ragdolldecap(self, dir * 220, 1)) return;
    MVR_HeadBurst(ragdollcut(self, 0), dir);
    entity fx = spawn();
    fx.owner = self;
    fx.think = MVR_NeckBleed;
    fx.lifetime_finished = time + clamp(cvar("vr_decap_fountain"), 0, 3);
    fx.nextthink = time + 0.1;
}

void() MVR_GibRigid =
{
    self.vr_rigid = TRUE;
    self.vr_spin = self.avelocity * 0.017453293;
    self.avelocity = '0 0 0';
    self.solid = 5;
    setsize(self, modelbounds(self, 0), modelbounds(self, 1));
    self.think = GibFade;
    self.nextthink = self.lifetime_finished;
}

void(entity gib) MVR_PhysicalGib =
{
    if (!cvar("vr_gore")) return;
    float count = 0;
    for (entity e = find(world, classname, "mvr_gib"); e; e = find(e, classname, "mvr_gib"))
        if (++count >= 96) return;
    gib.classname = "mvr_gib";
    gib.vr_prop_mass = 0.25;
    gib.vr_gib = TRUE;
    gib.think = MVR_GibRigid;
    gib.nextthink = time + 0.2;
}

