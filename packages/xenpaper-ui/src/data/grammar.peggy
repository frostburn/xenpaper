{
  function node(type, start, payload = {}) {
    return { type, delimiter: false, pos: start.offset, ...payload };
  }
  function delim(type, start, text) {
    return { type, delimiter: true, pos: start.offset, len: text.length };
  }
  function sumLen(nodes) { return (nodes || []).reduce((n, x) => n + (x?.len || 0), 0); }
}

XenpaperGrammar
  = p:ParamGroup? s:Sequence? {
      return node('XenpaperGrammar', location().start, {
        paramGroup: p || undefined,
        sequence: s || undefined,
        len: s ? s.len : 0
      });
    }

ParamGroup
  = start:Position params:Param tail:(_ Semicolon _ Param)* _ ":" {
      const all = [params, ...tail.map(t => t[3])];
      return node('ParamGroup', start, { params: all, len: sumLen(all) + 1 });
    }
Param = ParamEmbed
ParamEmbed = start:Position "embed" { return node('ParamEmbed', start, { len: 5 }); }

Sequence
  = start:Position items:(Comment / RatioChord / Note / Chord / Rest / SetterGroup / SetScale / SetRoot / BarLine / Whitespace)* {
      return node('Sequence', start, { items, len: sumLen(items) });
    }

Comment = start:Position "#" c:$[^\n]* { return node('Comment', start, { comment: c, len: c.length + 1 }); }

SetterGroup
  = start:Position "(" _ first:Setter rest:(_ Semicolon _ Setter)* _ ")" {
      const setters = [first, ...rest.map(r => r[3])];
      return node('SetterGroup', start, { setters, len: sumLen(setters) + 2 });
    }
Setter = SetBpm / SetBms / SetSubdivision / SetOsc / SetEnv / SetRuler
SetBpm = start:Position p:$("bpm:" [ \t]*) v:SetBpmValue { return node('SetBpm', start, { bpm: v.bpm, len: p.length + v.len }); }
SetBpmValue = start:Position n:$([0-9]+ ("." [0-9]+)?) { return node('SetBpmValue', start, { bpm: Number(n), len: n.length }); }
SetBms = start:Position p:$("bms:" [ \t]*) v:SetBmsValue { return node('SetBms', start, { bms: v.bms, len: p.length + v.len }); }
SetBmsValue = start:Position n:$([0-9]+ ("." [0-9]+)?) { return node('SetBmsValue', start, { bms: Number(n), len: n.length }); }
SetSubdivision = start:Position p:$(("div:")? [ \t]*) v:SetSubdivisionValue { return node('SetSubdivision', start, { subdivision: v.subdivision, denominator: v.denominator, len: p.length + v.len }); }
SetSubdivisionValue = start:Position s:$([0-9]+) d:($("/" [0-9]))? { const den = d ? Number(d[1]) : undefined; return node('SetSubdivisionValue', start, { subdivision: Number(s), denominator: den, len: s.length + (d ? d[0].length : 0) }); }
SetOsc = start:Position p:$("osc:" [ \t]*) o:$([a-z0-9]*) { return node('SetOsc', start, { osc: o, len: p.length + o.length }); }
SetEnv = start:Position p:$("env:" [ \t]*) v:$([0-9][0-9][0-9][0-9]) { return node('SetEnv', start, { a:Number(v[0]), d:Number(v[1]), s:Number(v[2]), r:Number(v[3]), len:p.length + v.length }); }
SetRuler = SetRulerRange / SetRulerPlot
SetRulerRange = start:Position "rl:" low:Pitch "," high:Pitch { return node('SetRulerRange', start, { low, high, len: 3 + 1 + low.len + high.len }); }
SetRulerPlot = start:Position "plot" { return node('SetRulerPlot', start, { len: 4 }); }

SetScale = start:Position "{" sc:Scale "}" { return node('SetScale', start, { scale: sc, len: sc.len + 2 }); }
SetRoot = start:Position "{r" p:Pitch "}" { return node('SetRoot', start, { pitch: p, len: p.len + 3 }); }
Scale = EdoScale / RatioChordScale / PitchGroupScale
EdoScale = start:Position d:$([0-9]+) "ed" o:$([oO0-9]) den:($("/" [0-9]))? {
  const octaveSize = (o.toLowerCase() === 'o') ? 2 : Number(o) / (den ? Number(den[1]) : 1);
  return node('EdoScale', start, { divisions: Number(d), octaveSize, len: d.length + 2 + o.length + (den ? den[0].length : 0) });
}
RatioChordScale = start:Position p:RatioChordPitchGroup m:ScaleOctaveMarker? { return node('RatioChordScale', start, { pitches: p, scaleOctaveMarker: m || undefined, len: sumLen(p) + (m ? m.len : 0) }); }
PitchGroupScale = start:Position pref:PitchGroupScalePrefix? p:PitchGroup m:ScaleOctaveMarker? { return node('PitchGroupScale', start, { pitchGroupScalePrefix: pref || undefined, pitches: p, scaleOctaveMarker: m || undefined, len: (pref ? pref.len : 0) + sumLen(p) + (m ? m.len : 0) }); }
PitchGroupScalePrefix = start:Position m:$('m' [ \t]*) { return node('PitchGroupScalePrefix', start, { prefix:'m', len:m.length }); }
ScaleOctaveMarker = start:Position "'" { return node('ScaleOctaveMarker', start, { len:1 }); }

Rest = start:Position "." { return node('Rest', start, { length: 1, len: 1 }); }
Note = start:Position p:Pitch t:Tail? { return node('Note', start, { pitch:p, tail:t || undefined, len:p.len + (t ? t.len : 0) }); }
Tail = Hold
Hold = start:Position v:$(("|"? "-")+ ) { return node('Hold', start, { length: v.replace(/[|]+/g, '').length, len: v.length }); }

Chord = start:Position "[" p:(RatioChordPitchGroup / PitchGroup) "]" t:Tail? { return node('Chord', start, { pitches:p, tail:t || undefined, len: sumLen(p) + (t ? t.len : 0) + 2 }); }
RatioChord = start:Position p:RatioChordPitchGroup t:Tail? { return node('RatioChord', start, { pitches:p, tail:t || undefined, len: sumLen(p) + (t ? t.len : 0) }); }
RatioChordPitchGroup = first:RatioChordPitch c1:Colon c2:Colon? second:RatioChordPitch rest:(Colon Colon? RatioChordPitch)* { return [first, c1, ...(c2 ? [c2] : []), second, ...rest.flat()]; }
RatioChordPitch = start:Position p:$([0-9]+) { return node('RatioChordPitch', start, { pitch:Number(p), len:p.length }); }

PitchGroup = first:Pitch rest:(_ Pitch)* { return [first, ...rest.flatMap(r => [r[0], r[1]])]; }
Pitch = start:Position o:OctaveModifier? v:(PitchCents / PitchHz / PitchOctaveDivision / PitchOctaveDivision2 / PitchRatio / PitchDegree) {
  if (!o) return node('Pitch', start, { value:v, len:v.len });
  return node('Pitch', start, { octave:o, value:v, len:o.len + v.len });
}
OctaveModifier = start:Position c:$(("'" / '"' / "`")+ ) {
  const octave = (c.split("'").length - 1) + ((c.split('"').length - 1) * 2) - (c.split('`').length - 1);
  return node('OctaveModifier', start, { octave, len:c.length });
}
PitchCents = start:Position c:$([0-9]+ ("." [0-9]*)? ) "c" { return node('PitchCents', start, { cents:Number(c), len:c.length + 1 }); }
PitchHz = start:Position h:$([0-9]+ ("." [0-9]*)? ) [hH][zZ] { return node('PitchHz', start, { hz:Number(h), len:h.length + 2 }); }
PitchOctaveDivision = start:Position n:$([0-9]+) [\\/] d:$([0-9]+) "o" o:$([0-9])? den:($("/" [0-9]))? {
  const os = Number(o || '2') / (den ? Number(den[1]) : 1);
  return node('PitchOctaveDivision', start, { numerator:Number(n), denominator:Number(d), octaveSize:os, len:n.length + d.length + (o||'').length + 2 + (den ? den[0].length : 0) });
}
PitchOctaveDivision2 = start:Position n:$([0-9]+) "\\" d:$([0-9]+) { return node('PitchOctaveDivision', start, { numerator:Number(n), denominator:Number(d), octaveSize:2, len:n.length + d.length + 1 }); }
PitchRatio = start:Position n:$([0-9]+) "/" d:$([0-9]+) { return node('PitchRatio', start, { numerator:Number(n), denominator:Number(d), len:n.length + d.length + 1 }); }
PitchDegree = start:Position d:$([0-9]+) { return node('PitchDegree', start, { degree:Number(d), len:d.length }); }

Semicolon = start:Position t:$(";" [ \t]*) { return delim('Semicolon', start, t); }
Colon = start:Position t:$(':' [ \t]*) { return delim('Colon', start, t); }
BarLine = start:Position "|" { return { type:'BarLine', delimiter:true, pos:start.offset, len:1 }; }
Whitespace = start:Position t:$([, \t\n\r]+) { return delim('Whitespace', start, t); }
_ = [ \t\n\r,]*
Position = &{ return true; }
