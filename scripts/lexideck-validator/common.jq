# Helpers shared by every spec version. Concatenated ahead of a spec-v<N>.jq file by validate-lexideck.sh.
# Expects `$entries` (JSON array of archive entry names) to be bound via --argjson.
def E($m): {level: "error", msg: $m};
def W($m): {level: "warning", msg: $m};
def isint: type == "number" and . == floor;
# Swift's JSONDecoder `.iso8601` strategy: whole seconds only, with Z or a ±HH:MM offset.
def isdate: type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(Z|[+-][0-9]{2}:[0-9]{2})$");
def isuuid: type == "string" and test("^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$");
def matches_type($t):
  if   $t == "string" then type == "string"
  elif $t == "int"    then isint
  elif $t == "number" then type == "number"
  elif $t == "bool"   then type == "boolean"
  elif $t == "date"   then isdate
  elif $t == "uuid"   then isuuid
  elif $t == "array"  then type == "array"
  elif $t == "object" then type == "object"
  elif ($t | startswith("enum:")) then
    (type == "string") and (. as $v | ($t | ltrimstr("enum:") | split("|")) | map(. == $v) | any)
  else false end;
# A Swift Optional may be absent or null; a non-Optional must be present and non-null.
def field($o; $where; $key; $t; $optional):
  if ($o | has($key) | not) then
    (if $optional then empty else E("\($where): missing required field \"\($key)\"") end)
  else
    $o[$key] as $v
    | if $v == null then
        (if $optional then empty else E("\($where).\($key): must not be null") end)
      elif ($v | matches_type($t)) then empty
      else E("\($where).\($key): expected \($t | sub("^enum:"; "one of ")), got \($v | tojson | .[0:60])")
      end
  end;
# $spec is an array of [key, type, optional] triples.
def check($where; $spec):
  if type != "object" then E("\($where): expected an object, got \(type)")
  else . as $o | $spec[] | . as [$k, $t, $opt] | field($o; $where; $k; $t; $opt)
  end;
def dups: group_by(.) | map(select(length > 1) | .[0]);
