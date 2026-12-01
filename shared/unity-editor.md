# Kompilace a testy v Unity Editoru přes Unity MCP

> **Rozsah:** Sdílený kontrakt pluginu `sagittaras`. Postup, kterým session
> v sériové oblasti (Unity, hlavní checkout otevřený v Editoru) ověří kompilaci
> a spustí Edit Mode testy nástroji Unity MCP (`mcp__unity-mcp__*`). Otevři ho,
> než v Editoru poprvé zkompiluješ nebo spustíš testy.

Postup je vytažený z osmi session běhu vectro-blast M1 (Unity 6000.3, balíček
`com.unity.ai.assistant`, 26. 11. 2026). Kroky bez značky prošly v transkriptu;
`(odvozeno)` značí krok, který z chyb vyplývá, ale v běhu nikdo nepoužil.

## Kompilace

1. Jedním `ToolSearch` načti
   `select:mcp__unity-mcp__Unity_ManageEditor,mcp__unity-mcp__Unity_RunCommand,mcp__unity-mcp__Unity_ReadConsole`.
   Volání bez schématu selže na hodnotě enumu (`get_state`, `reimport`).
2. `Unity_ManageEditor` s `{"Action":"GetState"}` — musí platit `IsPlaying: false`
   a `IsCompiling: false`. Hraje-li Editor, eskaluj; Play Mode ukončuje člověk.
3. `Unity_RunCommand` se skriptem, který zavolá
   `AssetDatabase.Refresh(ImportAssetOptions.ForceUpdate);` a
   `UnityEditor.Compilation.CompilationPipeline.RequestScriptCompilation();` —
   plně kvalifikovaně, krátké jméno skryje jmenný prostor obalu (`CS0234`). Volání
   obvykle blokuje přes kompilaci i reload domény, 10–15 s.
4. Znovu `GetState`. Je-li `IsCompiling` nebo `IsUpdating` pořád `true`, zavolej ho
   znovu. Na `WaitForCompletion` nespoléhej, vrací hned.
5. Že se nový kód opravdu načetl, dokaž `Unity_RunCommand` reflexí: typ nebo člen,
   který změna přidala či změnila, existuje v `AppDomain.CurrentDomain.GetAssemblies()`
   (`result.Log("Loaded: {0}", t != null)`). Je to jediná kontrola, která v běhu
   zachytila nepovedenou kompilaci — Editor po ní běží dál se starými assembly.
   Přidej i `result.Log("{0}", EditorUtility.scriptCompilationFailed)` (odvozeno).
6. Selhala-li, chyby čti `Unity_ReadConsole` s `{"Action":"Get","Types":["All"],"FilterText":"error CS"}`.
   Filtr `["Error"]` je nevrátí — chyby kompilátoru chodí jako `Log` (odvozeno).
   Celý `Editor.log` negrepuj, drží i staré chyby.

## Edit Mode testy

`Unity_RunCommand` s tímhle skriptem; výsledek se zapíše do souboru, cestu skript
vrátí v logu. Bez filtru assembly běží celá sada; v běhu trvala 5–16 s.

```csharp
using System;
using System.IO;
using System.Text;
using UnityEngine;
using UnityEditor;
using UnityEditor.TestTools.TestRunner.Api;

internal class ResultCallbacks : ICallbacks
{
    private readonly StringBuilder _sb = new StringBuilder();
    private readonly string _outPath;

    public ResultCallbacks(string outPath) { _outPath = outPath; }

    public void RunStarted(ITestAdaptor testsToRun) { }

    public void RunFinished(ITestResultAdaptor result)
    {
        _sb.Insert(0, "RUN: " + result.TestStatus + " pass=" + result.PassCount + " fail=" + result.FailCount
            + " skip=" + result.SkipCount + " inconclusive=" + result.InconclusiveCount + Environment.NewLine);
        File.WriteAllText(_outPath, _sb.ToString());
    }

    public void TestStarted(ITestAdaptor test) { }

    public void TestFinished(ITestResultAdaptor result)
    {
        if (!result.Test.IsSuite && result.TestStatus != TestStatus.Passed)
        {
            _sb.AppendLine(result.TestStatus + " " + result.Test.FullName + " :: " + result.Message);
        }
    }
}

internal class CommandScript : IRunCommand
{
    public void Execute(ExecutionResult result)
    {
        string outPath = Path.Combine(Path.GetTempPath(), "sagittaras-tests-" + Guid.NewGuid().ToString("N") + ".txt");
        TestRunnerApi api = ScriptableObject.CreateInstance<TestRunnerApi>();
        api.RegisterCallbacks(new ResultCallbacks(outPath));
        Filter filter = new Filter
        {
            testMode = TestMode.EditMode,
            assemblyNames = new[] { "<testovací assembly změny>" }
        };
        api.Execute(new ExecutionSettings(filter));
        result.Log("Results: {0}", outPath);
    }
}
```

Na výsledek počkej **jedním** voláním Bash v popředí, s cestou z řádku `Results:`
(log argumenty obaluje hranatými závorkami — ty do cesty nepatří):

```bash
F='<cesta>'; for i in $(seq 1 60); do [ -f "$F" ] && break; sleep 2; done; cat "$F"
```

První řádek `RUN: Passed … fail=0` je výsledek, který patří do řádku `Ověření:`
hlášení. Další řádky jmenují testy, které neprošly. Nedorazí-li soubor do dvou minut,
eskaluj.

Cestu vrací skript, protože každý běh potřebuje nový soubor — starý smazat nejde
(níže). Že `Path.GetTempPath()` z Editoru přečte Git Bash pod stejnou cestou, je
odvozeno; běh psal do pevné cesty ve scratchpadu.

## Co v Editoru nedělej

- `File.Delete` ve skriptu `Unity_RunCommand` — skončí `User interactions are not
  supported for MCP tool calls` (oba výskyty v běhu, bez něj tentýž skript prošel).
- `BindingFlags.NonPublic` — obal ho odmítne jako `unauthorized namespaces`.
- Vnořenou třídu s `private` — obal ji vytáhne do jmenného prostoru (`CS1527`);
  callback piš jako třídu nejvyšší úrovně s `internal`.
- `RunFinished(ITestRunnerResult)` — správná signatura je `RunFinished(ITestResultAdaptor)`.
- Čekání `sleep 45` (nástroj ho zablokuje), `Monitor` ani jiný hlídač na pozadí:
  v běhu se množily, hlásily zastaralé výsledky a po předání PR budily orchestrátor.
- Play Mode testy: reload domény by callback zahodil (odvozeno) — patří člověku.
