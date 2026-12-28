import EnsNormFormal

/-- Compare the ASCII submodel with the implementation on one name per line.
    Prefix successful outputs to distinguish the empty name from rejection.
    `-` also covers `'` (U+0027), whose mapping to U+2019 is outside the submodel;
    callers must exclude it from comparisons. -/
def main : IO Unit := do
  let input ← IO.getStdin
  let output ← IO.getStdout
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let chars := (line.dropSuffix "\n").toString.toList.map Char.toNat
    match EnsNormFormal.normalizeAsciiName chars with
    | none => output.putStrLn "-"
    | some cps => output.putStrLn ("+" ++ String.ofList (cps.map Char.ofNat))
