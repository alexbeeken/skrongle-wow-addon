// Builds the courses that come with the addon (Courses/<id>/) from
// skrongle.com's own built-in courses.
//
//   npm install fengari        (once, anywhere node can find it)
//   node .github/scripts/build-courses.js <site>/data/courses spanish french
//
// <site> is a checkout of the skrongle.com repository. For each course id the
// script reads <site>/data/courses/<id>/course.json and lessons/*/*.json,
// lays them out as the site's export does (format "skrongle-learning/1",
// without progress), and converts that with the addon's own importer,
// Core/Import.lua, run here by fengari. A bundled course is therefore exactly
// what pasting the site's export into the game would give, minus the
// learner's progress, plus what the export leaves out: whether the course has
// levels and its placement test (makeExtras). The result is written as Lua files of about 100 KB and
// their names are printed in TOC form: paste them into Skrongle.toc.
//
// A course built here has source "bundled": nothing is logged for sync. When
// the player later brings in their own copy from the site (same id), that
// copy replaces the bundled one (Core/Course.lua).
"use strict";

const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");

const ROOT = path.resolve(__dirname, "..", "..");
const CHUNK_BYTES = 100 * 1024;

// The activity the site's export gives each question shape. A shape that is
// not here (drawing, audio, notation) gets none and the importer leaves the
// question out, as it does for a real export.
const ACTIVITY_OF_SHAPE = {
  "choice": "choice.pick.text",
  "claim": "claim.pick.text",
  "text-answer": "text-answer.type.text",
  "quantity": "quantity.type.text",
};

// A question as the export gives it: every list present, the activity named,
// and a true-or-false claim with its two options and a capitalised answer.
function exportQuestion(question) {
  const out = Object.assign({ options: [], accepted_answers: [], teaches: [], hints: [] }, question,
    { activity: ACTIVITY_OF_SHAPE[question.shape] });
  if (question.shape === "claim") {
    out.options = ["True", "False"];
    out.correct_answer = /^true$/i.test(String(question.correct_answer)) ? "True" : "False";
  }
  return out;
}

function readJson(file) {
  return JSON.parse(fs.readFileSync(file, "utf8"));
}

// The site's files for one course, laid out as its export.
function makeExport(dir) {
  const course = readJson(path.join(dir, "course.json"));
  const lessons = [];
  const lessonsDir = path.join(dir, "lessons");
  for (const level of fs.readdirSync(lessonsDir).sort()) {
    const levelDir = path.join(lessonsDir, level);
    if (!fs.statSync(levelDir).isDirectory()) continue;
    for (const file of fs.readdirSync(levelDir).sort()) {
      if (file.endsWith(".json")) lessons.push(readJson(path.join(levelDir, file)));
    }
  }
  lessons.sort((a, b) => (a.order || 0) - (b.order || 0) || (a.id < b.id ? -1 : 1));

  const units = [];
  for (const unit of course.units || []) {
    const inUnit = lessons.filter((lesson) => lesson.unit === unit.id);
    if (inUnit.length === 0) continue;
    units.push({
      title: unit.title,
      lessons: inUnit.map((lesson) => ({
        id: lesson.id, slug: lesson.slug, title: lesson.title, set: "new", skipped: false,
        content: Object.assign({}, lesson, {
          quiz: (lesson.quiz || []).map(exportQuestion),
        }),
      })),
    });
  }
  const placed = units.reduce((n, unit) => n + unit.lessons.length, 0);
  if (placed !== lessons.length) {
    throw new Error(`${course.id}: ${lessons.length - placed} lesson(s) belong to no unit of course.json`);
  }
  return {
    format: "skrongle-learning/1",
    course: { id: course.id, title: course.title, subject: course.subject, terms: course.terms, meanings: course.meanings },
    units,
  };
}

// The site's default for a course with levels and no placement.json of its
// own: the blank test its course editor adds, three questions drawn from each
// level's lessons.
const DEFAULT_PER_UNIT = 3;

// What the export does not carry and a built-in course needs: whether the
// units are levels (course.json "levels"), and then the placement test
// (placement.json beside course.json, in the site's format; its unit ids
// become the unit titles the addon knows units by).
function makeExtras(dir) {
  const course = readJson(path.join(dir, "course.json"));
  if (course.levels !== true) return { levels: false };
  const file = path.join(dir, "placement.json");
  const raw = fs.existsSync(file) ? readJson(file) : { random_per_unit: DEFAULT_PER_UNIT };
  const titles = new Map((course.units || []).map((unit) => [unit.id, unit.title]));
  const questions = (raw.questions || []).filter((q) => titles.has(q.unit)).map((q) => (
    { unit: titles.get(q.unit), prompt: q.prompt, options: q.options, answer: q.answer }));
  return { levels: true, placement: { perUnit: raw.random_per_unit || 0, questions } };
}

// Lua ----------------------------------------------------------------------------------

const LUA = `
local ns = { L = setmetatable({}, { __index = function(_, key) return key; end }), Debug = {} };
ns.On = function() end
ns.Now = function() return 0; end
Skrongle = {};
local function Load(file) assert(load(readfile(file), "@" .. file))("Skrongle", ns); end
Load("Core/Text.lua");
Load("Core/Json.lua");
Load("Core/Import.lua");

local function Quote(s)
  return '"' .. s:gsub('[\\\\"%c]', function(c)
    if c == "\\\\" then return "\\\\\\\\"; elseif c == '"' then return '\\\\"'; elseif c == "\\n" then return "\\\\n"; end
    return ("\\\\%03d"):format(c:byte());
  end) .. '"';
end

local function Write(value, indent, out)
  local kind = type(value);
  if kind == "string" then
    out[#out + 1] = Quote(value);
  elseif kind == "number" then
    out[#out + 1] = value == math.floor(value) and ("%d"):format(value) or ("%.14g"):format(value);
  elseif kind == "boolean" then
    out[#out + 1] = value and "true" or "false";
  elseif kind == "table" then
    local inner = indent .. "  ";
    local n = #value;
    local keys = {};
    for key in pairs(value) do
      if not (type(key) == "number" and key >= 1 and key <= n and key == math.floor(key)) then
        assert(type(key) == "string" and key:find("^[%a_][%w_]*$"), "unusable key");
        keys[#keys + 1] = key;
      end
    end
    table.sort(keys);
    if n == 0 and #keys == 0 then
      out[#out + 1] = "{}";
      return;
    end
    out[#out + 1] = "{\\n";
    for i = 1, n do
      out[#out + 1] = inner;
      Write(value[i], inner, out);
      out[#out + 1] = ",\\n";
    end
    for i = 1, #keys do
      out[#out + 1] = inner .. keys[i] .. " = ";
      Write(value[keys[i]], inner, out);
      out[#out + 1] = ",\\n";
    end
    out[#out + 1] = indent .. "}";
  else
    error("unusable value: " .. kind);
  end
end

local function Text(value)
  local out = {};
  Write(value, "", out);
  return table.concat(out);
end

-- Returns the course table as Lua text, the lesson tables as Lua texts, and a line of numbers.
function Build(json, version, extrasJson)
  local export, problem = ns.Json.Decode(json);
  assert(export ~= nil, problem);
  local extras = assert(ns.Json.Decode(extrasJson));
  local pack, stats = ns.Import.Convert(export);
  assert(pack, stats);
  local course = pack.course;
  -- Not a copy of somebody's course on the site: no progress, nothing to sync.
  course.source = "bundled";
  course.version = version;
  course.exportedAt, course.ack, course.resumeLesson = nil, nil, nil;
  course.words = {};
  course.goal = { points = 0, of = 20, streakDays = 0 };
  if extras.levels == true then
    course.levels = true;
    course.placement = extras.placement;
  end
  local lessons = {};
  for i = 1, #pack.lessons do
    pack.lessons[i].progress = nil;
    lessons[i] = Text(pack.lessons[i]);
  end
  return Text(course), lessons,
    ("%d lessons, %d questions (%d left out), %d words"):format(stats.lessons, stats.questions, stats.skipped, stats.words);
end
`;

function newLua() {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  lua.lua_pushcfunction(L, (state) => {
    const file = lua.lua_tojsstring(state, 1);
    lua.lua_pushstring(state, fs.readFileSync(path.join(ROOT, file)));
    return 1;
  });
  lua.lua_setglobal(L, to_luastring("readfile"));
  if (lauxlib.luaL_loadbuffer(L, to_luastring(LUA), null, to_luastring("build")) || lua.lua_pcall(L, 0, 0, 0)) {
    throw new Error(lua.lua_tojsstring(L, -1));
  }
  return L;
}

function build(L, exported, version, extras) {
  lua.lua_getglobal(L, to_luastring("Build"));
  lua.lua_pushstring(L, to_luastring(JSON.stringify(exported)));
  lua.lua_pushstring(L, to_luastring(version));
  lua.lua_pushstring(L, to_luastring(JSON.stringify(extras)));
  if (lua.lua_pcall(L, 3, 3, 0)) {
    throw new Error(lua.lua_tojsstring(L, -1));
  }
  const summary = lua.lua_tojsstring(L, -1);
  const lessons = [];
  const count = lua.lua_rawlen(L, -2);
  for (let i = 1; i <= count; i++) {
    lua.lua_rawgeti(L, -2, i);
    lessons.push(Buffer.from(lua.lua_tostring(L, -1)).toString("utf8"));
    lua.lua_pop(L, 1);
  }
  const course = Buffer.from(lua.lua_tostring(L, -3)).toString("utf8");
  lua.lua_pop(L, 3);
  return { course, lessons, summary };
}

// Files --------------------------------------------------------------------------------

function main() {
  const [source, ...ids] = process.argv.slice(2);
  if (!source || ids.length === 0) {
    console.error("usage: node .github/scripts/build-courses.js <site>/data/courses <course id>...");
    process.exit(2);
  }
  const L = newLua();
  const toc = [];
  for (const id of ids) {
    const exported = makeExport(path.join(source, id));
    const version = crypto.createHash("sha256").update(JSON.stringify(exported)).digest("hex").slice(0, 16);
    const built = build(L, exported, version, makeExtras(path.join(source, id)));
    const header = `-- Generated by .github/scripts/build-courses.js from skrongle.com's "${id}" course. Do not edit by hand.\n`;
    const dir = path.join(ROOT, "Courses", id);
    fs.rmSync(dir, { recursive: true, force: true });
    fs.mkdirSync(dir, { recursive: true });

    const files = [["course.lua", `${header}Skrongle.RegisterCourse(${built.course})\n`]];
    let chunk = header;
    const flush = () => {
      if (chunk !== header) {
        files.push([`lessons_${String(files.length).padStart(3, "0")}.lua`, chunk]);
        chunk = header;
      }
    };
    for (const lesson of built.lessons) {
      const call = `Skrongle.RegisterLesson(${JSON.stringify(id)}, ${lesson})\n`;
      if (chunk !== header && Buffer.byteLength(chunk) + Buffer.byteLength(call) > CHUNK_BYTES) flush();
      chunk += call;
    }
    flush();
    let bytes = 0;
    for (const [name, text] of files) {
      fs.writeFileSync(path.join(dir, name), text);
      bytes += Buffer.byteLength(text);
      toc.push(`Courses\\${id}\\${name}`);
    }
    console.error(`${id}: ${built.summary}; ${files.length} files, ${Math.round(bytes / 1024)} KB, version ${version}`);
  }
  console.log(toc.join("\n"));
}

main();
