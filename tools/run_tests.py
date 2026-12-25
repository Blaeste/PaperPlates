"""Paper Plates : lance tests/test_*.lua hors du jeu, chacun dans un état Lua neuf, avec Lua 5.1 puis LuaJIT, en parallèle.
Usage : python tools/run_tests.py [motif] [--strict]        (il faut « pip install lupa »)

Dans un test :
  ROOT, ENGINE ("lua51" | "luajit21"), LoadAddonFile("PaperPlates/Core.lua", ns)
  Sim(options)            partie neuve (tools/sim/platesim.lua) ; Sim() remet aussi _G à neuf
  Test(nom, f)            un cas ; à la fin, S.Check() de chaque partie ouverte (erreurs Lua, globaux, secrets gardés...)
  Bug(nom, f)             montre un défaut CONNU du noyau : affiché tant qu'il existe, en échec seulement avec --strict
  eq(obtenu, attendu, message), Say(texte)
"""
import glob, importlib, os, re, sys, time
from concurrent.futures import ProcessPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
ADDONS = ("PaperPlates", "PaperPlates_Options")
PRELUDE = r'''
ROOT, ENGINE = ...
local base, opened, early = {}, {}, nil
CASES, OUT, BUGS, FAILS = 0, {}, {}, {}
local realPcall, realError, realTostring = pcall, error, tostring
function LoadAddonFile(rel, ns)
    local S = opened[#opened]
    if S then return S.LoadFile(rel, ns) end
    local f, err = loadfile(ROOT .. "/" .. rel)
    if not f then error(err, 2) end
    return f(rel:match("^[^/]+"), ns)
end
function Sim(options)
    if opened[1] then early = early or opened[#opened].Check() end      -- la partie d'avant se contrôle avant de vider _G
    for k in pairs(_G) do if base[k] == nil then _G[k] = nil end end
    for k, v in pairs(base) do if k ~= "CASES" then _G[k] = v end end
    local S = assert(loadfile(ROOT .. "/tools/sim/platesim.lua"))(ROOT, options)
    opened[#opened + 1] = S
    return S
end
function Say(t) OUT[#OUT + 1] = realTostring(t) end
function eq(a, b, m)
    CASES = CASES + 1
    if a ~= b then realError((m or "valeur") .. " : obtenu " .. realTostring(a) .. ", attendu " .. realTostring(b), 2) end
end
local function run(f)
    opened, early = {}, nil
    local ok, err = realPcall(f)
    if ok then
        CASES = CASES + #opened
        local why = early or opened[1] and opened[#opened].Check()
        if why then ok, err = false, why end
    else                                           -- une erreur Lua de l'addon explique souvent l'échec
        for i = 1, #opened do
            if opened[i].errors[1] then err = realTostring(err) .. "\n        erreur de l'addon : " .. opened[i].errors[1] break end
        end
    end
    opened = {}
    return ok, err
end
function Test(name, f)
    local ok, err = run(f)
    if not ok then FAILS[#FAILS + 1] = name .. "\n        " .. realTostring(err) end
end
function Bug(name, f)
    local ok, err = run(f)
    if ok then Say("corrigé, remplacer Bug par Test : " .. name) else BUGS[#BUGS + 1] = name .. "\n        " .. realTostring(err) end
end
for k, v in pairs(_G) do base[k] = v end
'''


def text(v):
    return v.decode("utf-8", "replace") if isinstance(v, bytes) else str(v)


def run(job):
    path, vm = job
    t = time.time()
    cases, out, bugs, fails = 0, [], [], []
    try:
        L = importlib.import_module("lupa." + vm).LuaRuntime(unpack_returned_tuples=True)
        L.execute(PRELUDE, ROOT, vm)
        err = L.eval("function(p) local f, e = loadfile(p) if not f then return e end"
                     " local ok, m = xpcall(f, debug.traceback) if not ok then return m end end")(path)
        cases = int(L.eval("CASES"))
        out, bugs, fails = ([text(v) for v in L.eval(k).values()] for k in ("OUT", "BUGS", "FAILS"))
        if err:
            fails.append(text(err))
    except Exception as e:                          # panne du lanceur ou de Lua lui-même
        fails.append(str(e))
    return path, vm, cases, time.time() - t, out, bugs, fails


# ---------------------------------------------------------------- contrôles sans lancer l'addon

def read(path):
    with open(path, encoding="utf-8-sig") as f:
        return f.read()


def lua_string(s):
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


KEY = re.compile(r'\bL\["((?:[^"\\]|\\.)*)"\]')
LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
TRAD = re.compile(r'^\s*\w+\["((?:[^"\\]|\\.)*)"\]\s*=', re.M)


def check_files():
    """.toc complets, fichiers qui compilent, traductions. Renvoie : fautes, résumé, traductions qui ne servent plus."""
    from lupa import lua51
    bad, known, used, count, literals = [], {}, {}, 0, set()
    compile_ = lua51.LuaRuntime().eval("function(s, n) local f, e = loadstring(s, '@' .. n) return e end")
    for addon in ADDONS:
        toc = f"{ROOT}/{addon}/{addon}.toc"
        if not os.path.exists(toc):
            print(f"  {addon} : pas encore de .toc, contrôle sauté")
            continue
        listed = [l.strip().replace("\\", "/") for l in read(toc).splitlines() if l.strip() and not l.startswith("#")]
        real = {os.path.relpath(p, f"{ROOT}/{addon}").replace("\\", "/") for p in glob.glob(f"{ROOT}/{addon}/**/*.lua", recursive=True)}
        bad += [f"{addon}.toc cite {f}, introuvable" for f in listed if not os.path.exists(f"{ROOT}/{addon}/{f}")]
        bad += [f"{addon}/{f} n'est pas dans le .toc" for f in sorted(real - set(listed))]
        known[addon], used[addon] = set(), {}
        for f in sorted(real):
            src = read(f"{ROOT}/{addon}/{f}")
            count += 1
            err = compile_(src, f"{addon}/{f}")
            if err:
                bad.append(f"ne compile pas : {err}")
            if f.startswith("Locales/"):
                known[addon] |= {lua_string(k) for k in TRAD.findall(src)}
            else:
                code = re.sub(r"--[^\n]*", "", src)
                literals |= {lua_string(k) for k in LITERAL.findall(code)}      # L[variable] : le texte est écrit ailleurs entre guillemets
                for k in KEY.findall(code):
                    used[addon].setdefault(lua_string(k), f)
    # libellés du schéma : lus dans Styles.lua réellement chargé
    lua = lua51.LuaRuntime()
    labels = lua.eval(r'''function(path)
        local ns, out = { A = {} }, {}
        assert(loadfile(path))("PaperPlates", ns)
        local S = ns.Styles
        for _, v in pairs(S.LABELS) do out[#out + 1] = v end
        for _, list in ipairs({ S.TEXTURES, S.FONTS, S.LIST }) do for _, t in ipairs(list) do out[#out + 1] = t[2] end end
        for _, t in ipairs(S.LIST) do out[#out + 1] = t[3] end
        local function walk(t)
            if t.label then
                out[#out + 1] = t.label
                for _, c in ipairs(t.choices or {}) do out[#out + 1] = c[2] end
            else for _, v in pairs(t) do walk(v) end end
        end
        walk(S.SCHEMA)
        return out
    end''')(f"{ROOT}/PaperPlates/Styles.lua")
    for v in labels.values():
        used["PaperPlates"].setdefault(text(v), "Styles.lua")
    n = 0
    for addon, keys in used.items():
        ok = known["PaperPlates"] | known[addon]
        n += len(keys)
        bad += [f"{addon}/{f} : sans traduction anglaise : {k}" for k, f in keys.items() if k not in ok]
    literals |= {text(v) for v in labels.values()}
    stale = [f"{addon} : {k}" for addon in known for k in sorted(known[addon] - literals)]
    return bad, f"{count} fichiers compilés, {n} textes traduits", stale


SECRET_API = ("UnitHealth|UnitHealthMax|UnitHealthPercent|UnitName|UnitGUID|UnitClass|UnitPower|UnitPowerMax|UnitCastingInfo|UnitChannelInfo|"
              "GetRaidTargetIndex|GetComboPoints|UnitIsUnit|UnitThreatSituation|UnitDetailedThreatSituation|UnitThreatLeadSituation|"
              "UnitGroupRolesAssigned|UnitExists|UnitCreatureID|IsInInstance|GetInstanceInfo")


def check_rules():
    """Règles d'or lisibles dans le texte (ARCHITECTURE §2). Vérification simple : elle ne remplace pas une relecture."""
    bad = []
    for path in sorted(glob.glob(f"{ROOT}/PaperPlates/*.lua")):
        name, lines = os.path.basename(path), [re.sub(r"--.*", "", l) for l in read(path).splitlines()]
        for i, line in enumerate(lines, 1):
            def flag(why):
                bad.append(f"{name}:{i} : {why} : {line.strip()}")
            if re.search(r":(GetText|GetValue|GetStringWidth|GetUnboundedStringWidth|GetMinMaxValues)\(", line):
                flag("relit un widget")
            if "hooksecurefunc" in line or re.search(r"\b(loadstring|setfenv|getfenv)\b", line):
                flag("fonction interdite par le projet")
            if name != "Diag.lua" and re.search(r"(?<![\w.])(%s)\(" % SECRET_API, line):
                flag("appel direct d'une fonction qui peut répondre par un secret (passer par Ask ou pcall)")
            # variables reçues d'un pcall sur une API secrète : pas de test avant type(v) == "nil" ou IsSecret(v)
            m = re.search(r"(?:local )?ok\d?, ([\w, ]+?) = pcall\((%s)\b" % SECRET_API, line)
            for var in (v.strip() for v in m[1].split(",")) if m else ():
                if var == "_":
                    continue
                for j in range(i, min(i + 14, len(lines))):
                    l = lines[j]
                    if not l.strip() or re.match(r"end\b|(local )?function\b", l):
                        break
                    if re.search(r"IsSecret\(%s\)|type\(%s\)" % (var, var), l) or re.search(r"\b%s\b.* = pcall" % var, l):
                        break
                    if re.search(r"\b(if|elseif|and|or|not)\s+%s\b(?!\s*\()|\b%s\s*(==|~=|<|>|\+|-|\*|/|\.\.)" % (var, var), l):
                        bad.append(f"{name}:{j + 1} : « {var} » testé avant IsSecret : {l.strip()}")
                        break
    return bad


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    strict, pat = "--strict" in sys.argv, args[0] if args else ""
    sys.stdout.reconfigure(encoding="utf-8")
    t0, bad, cases, known = time.time(), 0, 0, {}
    if not pat:
        faults, summary, stale = check_files()
        faults += check_rules()
        bad += len(faults)
        print(f"{'ECHEC' if faults else 'OK   '} fichiers et règles : {summary}")
        for f in faults:
            print("      " + f)
        if stale:
            print(f"AVERT {len(stale)} traduction(s) anglaise(s) qui ne serve(nt) plus :")
            for k in stale:
                print("      " + k)
    files = [f for f in sorted(glob.glob(ROOT + "/tests/test_*.lua")) if pat in os.path.basename(f)]
    jobs = [(f.replace("\\", "/"), vm) for f in files for vm in ("lua51", "luajit21")]
    with ProcessPoolExecutor(min(12, os.cpu_count() or 2)) as ex:
        for path, vm, n, dt, out, bugs, fails in ex.map(run, jobs):
            cases += n
            bad += len(fails)
            print(f"{'ECHEC' if fails else 'OK   '} {os.path.basename(path):24} {vm:9} {n:6} controles {dt:5.1f} s")
            for f in fails:
                print("      ECHEC " + f)
            for b in bugs:
                known.setdefault(b.split("\n")[0], b)
            for o in out:
                print("      " + o.replace("\n", "\n      "))
    if known:
        print(f"\n{len(known)} défaut(s) connu(s) du noyau, montré(s) par un test :")
        for b in known.values():
            print("  BUG " + b)
        bad += len(known) if strict else 0
    print(f"\n{len(jobs)} lots, {cases} controles, {bad} echec(s), {len(known)} defaut(s) connu(s), {time.time() - t0:.1f} s")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
