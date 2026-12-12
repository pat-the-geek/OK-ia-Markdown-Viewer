/* =========================================================================
   md Viewer — la coloration du code (1.7, Patrick, 12/12/2026 : « On fait la coloration du code »).

   Un bloc ```swift, ```python, ```json… prend les couleurs de son langage : mots-clés, chaînes,
   commentaires, nombres, types, appels. Maison et petit, sans bibliothèque : tout reste sur
   l'appareil, rien ne se télécharge. Un bloc sans langage, ou d'un langage inconnu, reste tel quel.

   À part de render.js et de style.css, que fornews copie (comme graphiques.js). Le texte du bloc ne
   change pas : seules des <span> l'entourent, que les exports Word et PowerPoint traversent (ils
   gardent le texte, sans la couleur) et que le PDF imprime en couleur.
   ========================================================================= */
(function () {
  'use strict';

  function echapper(s) {
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }
  function mots(liste) { return '\\b(?:' + liste.split(' ').join('|') + ')\\b'; }

  // Les morceaux communs.
  var NOMBRE = '\\b(?:0[xX][\\da-fA-F_]+|0[bB][01_]+|\\d[\\d_]*(?:\\.\\d[\\d_]*)?(?:[eE][+-]?\\d+)?)\\b';
  var CHAINE_DOUBLE = '"(?:[^"\\\\\\n]|\\\\.)*"';
  var CHAINE_SIMPLE = "'(?:[^'\\\\\\n]|\\\\.)*'";
  var CHAINE_GABARIT = '`(?:[^`\\\\]|\\\\.)*`';
  var COMMENTAIRE_C = '//[^\\n]*|/\\*[\\s\\S]*?\\*/';
  var COMMENTAIRE_DIESE = '#[^\\n]*';
  var TYPE = '\\b[A-Z][A-Za-z0-9_]*\\b';
  var APPEL = '\\b[a-zA-Z_][\\w]*(?=\\s*\\()';

  // Une famille « comme le C » : les commentaires //, les chaînes, ses mots-clés.
  function commeC(motsCles, extra) {
    var r = [['c', COMMENTAIRE_C]].concat(extra || []);
    return r.concat([['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE], ['k', mots(motsCles)],
                     ['l', mots('true false null nil undefined None')], ['n', NOMBRE],
                     ['t', TYPE], ['f', APPEL]]);
  }

  var JS = 'async await break case catch class const continue debugger default delete do else export extends finally for from function get if import in instanceof let new of return set static super switch this throw try typeof var void while with yield as interface type enum implements private protected public readonly declare namespace abstract keyof';
  var SWIFT = 'actor associatedtype async await break case catch class continue default defer deinit do else enum extension fallthrough fileprivate final for func guard if import in init inout internal is lazy let mutating nonisolated open operator override private protocol public repeat rethrows return self Self some any static struct subscript super switch throw throws try typealias var weak where while unowned convenience required dynamic indirect';
  var JAVA = 'abstract assert break case catch class const continue default do else enum extends final finally for goto if implements import instanceof interface native new package private protected public return static strictfp super switch synchronized this throw throws transient try void volatile while var record sealed permits yield boolean byte char double float int long short';
  var KOTLIN = 'as break class continue do else for fun if in interface is object package return super this throw try typealias val var when while by catch constructor data enum get import init inner internal lateinit open override private protected public sealed set suspend companion const';
  var C = 'auto break case char const continue default do double else enum extern float for goto if inline int long register restrict return short signed sizeof static struct switch typedef union unsigned void volatile while bool class namespace template typename public private protected virtual override new delete this using try catch throw nullptr constexpr noexcept';
  var CS = 'abstract as base bool break byte case catch char checked class const continue decimal default delegate do double else enum event explicit extern finally fixed float for foreach goto if implicit in int interface internal is lock long namespace new object operator out override params private protected public readonly ref return sbyte sealed short sizeof static string struct switch this throw try typeof uint ulong unchecked unsafe ushort using virtual void volatile while var async await record get set init';
  var GO = 'break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var';
  var RUST = 'as async await break const continue crate dyn else enum extern fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait type unsafe use where while';
  var PHP = 'abstract and array as break callable case catch class clone const continue declare default do echo else elseif empty enddeclare endfor endforeach endif endswitch endwhile extends final finally fn for foreach function global goto if implements include instanceof interface isset list match namespace new or print private protected public readonly require return static switch throw trait try unset use var while yield';
  var PY = 'and as assert async await break class continue def del elif else except finally for from global if import in is lambda nonlocal not or pass raise return try while with yield match case self';
  var RUBY = 'alias and begin break case class def defined do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require attr_accessor attr_reader puts';
  var SH = 'if then else elif fi for while until do done case esac in function return local export readonly declare unset shift source exit echo cd set';
  var SQL = 'select from where and or not insert into values update set delete create table view index drop alter add column primary key foreign references join inner left right outer full on as group by order having limit offset union all distinct case when then else end is null like in between exists asc desc with returning default constraint unique check begin commit rollback transaction count sum avg min max';

  var REGLES = {
    js: commeC(JS, [['s', CHAINE_GABARIT]]),
    swift: commeC(SWIFT, [['s', '"""[\\s\\S]*?"""'], ['p', '[@#][A-Za-z_]\\w*']]),
    java: commeC(JAVA, [['p', '@[A-Za-z_]\\w*']]),
    kotlin: commeC(KOTLIN, [['s', '"""[\\s\\S]*?"""'], ['p', '@[A-Za-z_]\\w*']]),
    c: commeC(C, [['p', '^[ \\t]*#[ \\t]*\\w+[^\\n]*']]),
    cs: commeC(CS, [['p', '^[ \\t]*\\[[A-Za-z][^\\]\\n]*\\]']]),
    go: commeC(GO, [['s', CHAINE_GABARIT]]),
    rust: commeC(RUST, [['p', '#!?\\[[^\\]\\n]*\\]'], ['f', '\\b[a-z_]\\w*!']]),
    php: commeC(PHP, [['c', '#[^\\n]*'], ['v', '\\$[A-Za-z_]\\w*']]),
    python: [['s', '[rRbBfFuU]{0,2}"""[\\s\\S]*?"""'], ['s', "[rRbBfFuU]{0,2}'''[\\s\\S]*?'''"],
             ['c', COMMENTAIRE_DIESE], ['s', '[rRbBfFuU]{0,2}' + CHAINE_DOUBLE], ['s', '[rRbBfFuU]{0,2}' + CHAINE_SIMPLE],
             ['p', '^[ \\t]*@[\\w.]+'], ['k', mots(PY)], ['l', mots('True False None')], ['n', NOMBRE],
             ['t', TYPE], ['f', APPEL]],
    ruby: [['c', COMMENTAIRE_DIESE], ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE], ['v', ':[A-Za-z_]\\w*|@{1,2}[A-Za-z_]\\w*'],
           ['k', mots(RUBY)], ['n', NOMBRE], ['t', TYPE]],
    sh: [['c', '(?:^|(?<=\\s))#[^\\n]*'], ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE],
         ['v', '\\$\\{[^}\\n]*\\}|\\$[A-Za-z_]\\w*|\\$[0-9@#?*!$-]'], ['k', mots(SH)],
         ['p', '(?:^|(?<=\\s))--?[A-Za-z][\\w-]*'], ['n', NOMBRE]],
    sql: [['c', '--[^\\n]*|/\\*[\\s\\S]*?\\*/'], ['s', CHAINE_SIMPLE], ['s', CHAINE_DOUBLE],
          ['k', '(?i)' + mots(SQL)], ['l', '(?i)\\b(?:true|false|null)\\b'], ['n', NOMBRE], ['f', APPEL]],
    json: [['a', CHAINE_DOUBLE + '(?=\\s*:)'], ['s', CHAINE_DOUBLE], ['l', mots('true false null')],
           ['n', '-?' + NOMBRE], ['c', COMMENTAIRE_C]],
    yaml: [['c', '(?:^|(?<=\\s))#[^\\n]*'], ['a', '^[ \\t]*(?:- )?[\\w.\\-"\' ]+?(?=:(?:\\s|$))'],
           ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE], ['l', mots('true false null yes no on off')],
           ['n', NOMBRE], ['p', '^(?:---|\\.\\.\\.)$|[&*][\\w-]+']],
    toml: [['c', '[#;][^\\n]*'], ['p', '^[ \\t]*\\[[^\\]\\n]*\\]'], ['a', '^[ \\t]*[\\w.\\-"]+(?=\\s*=)'],
           ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE], ['l', mots('true false')], ['n', NOMBRE]],
    html: [['c', '<!--[\\s\\S]*?-->'], ['p', '<!DOCTYPE[^>]*>|<\\?[\\s\\S]*?\\?>'],
           ['m', '</?[A-Za-z][\\w:.-]*|/?>'], ['a', '\\b[A-Za-z_:][\\w:.-]*(?==)'],
           ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE]],
    css: [['c', '/\\*[\\s\\S]*?\\*/'], ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE], ['p', '@[\\w-]+'],
          ['a', '[\\w-]+(?=\\s*:[^:{;]*[;}\\n])'], ['n', '#[\\da-fA-F]{3,8}\\b|-?\\d*\\.?\\d+(?:%|[a-zA-Z]+)?'],
          ['m', '[.#][A-Za-z_][\\w-]*'], ['k', '!important']],
    diff: [['+', '^\\+[^\\n]*'], ['-', '^-[^\\n]*'], ['p', '^@@[^\\n]*|^(?:diff|index|---|\\+\\+\\+) [^\\n]*']],
    dockerfile: [['c', COMMENTAIRE_DIESE], ['k', '(?i)^[ \\t]*(?:FROM|RUN|CMD|LABEL|EXPOSE|ENV|ADD|COPY|ENTRYPOINT|VOLUME|USER|WORKDIR|ARG|ONBUILD|STOPSIGNAL|HEALTHCHECK|SHELL|AS)\\b'],
                 ['s', CHAINE_DOUBLE], ['s', CHAINE_SIMPLE], ['v', '\\$\\{[^}\\n]*\\}|\\$[A-Za-z_]\\w*']],
  };

  // Les noms qu'on écrit après ```, vers une famille.
  var ALIAS = {
    javascript: 'js', jsx: 'js', mjs: 'js', cjs: 'js', ts: 'js', typescript: 'js', tsx: 'js', node: 'js',
    swift: 'swift', java: 'java', kotlin: 'kotlin', kt: 'kotlin', kts: 'kotlin', scala: 'java', groovy: 'java',
    dart: 'java', c: 'c', h: 'c', cpp: 'c', 'c++': 'c', cc: 'c', hpp: 'c', cxx: 'c', objc: 'c',
    'objective-c': 'c', objectivec: 'c', cs: 'cs', csharp: 'cs', 'c#': 'cs', go: 'go', golang: 'go',
    rust: 'rust', rs: 'rust', php: 'php', python: 'python', py: 'python', python3: 'python', ruby: 'ruby',
    rb: 'ruby', bash: 'sh', sh: 'sh', shell: 'sh', zsh: 'sh', console: 'sh', terminal: 'sh', shellscript: 'sh',
    sql: 'sql', mysql: 'sql', postgresql: 'sql', postgres: 'sql', sqlite: 'sql', plsql: 'sql',
    json: 'json', jsonc: 'json', json5: 'json', yaml: 'yaml', yml: 'yaml', toml: 'toml', ini: 'toml',
    cfg: 'toml', conf: 'toml', html: 'html', htm: 'html', xml: 'html', svg: 'html', xhtml: 'html',
    plist: 'html', vue: 'html', css: 'css', scss: 'css', less: 'css', sass: 'css', diff: 'diff',
    patch: 'diff', dockerfile: 'dockerfile', docker: 'dockerfile'
  };

  var compilees = {};
  function expression(famille) {
    if (compilees[famille]) return compilees[famille];
    var regles = REGLES[famille];
    var sansCasse = false;
    var morceaux = regles.map(function (r) {
      var src = r[1];
      if (src.indexOf('(?i)') === 0) { sansCasse = true; src = src.slice(4); }
      return '(' + src + ')';
    });
    var re = new RegExp(morceaux.join('|'), 'gm' + (sansCasse ? 'i' : ''));
    compilees[famille] = { re: re, classes: regles.map(function (r) { return r[0]; }) };
    return compilees[famille];
  }

  function colorer(texte, famille) {
    var e = expression(famille);
    var re = e.re, html = '', dernier = 0, m;
    re.lastIndex = 0;
    while ((m = re.exec(texte)) !== null) {
      if (m[0] === '') { re.lastIndex++; continue; }
      var i = 1;
      while (i < m.length && m[i] === undefined) i++;
      html += echapper(texte.slice(dernier, m.index)) +
              '<span class="okia-tk-' + (e.classes[i - 1] === '+' ? 'ajout' : e.classes[i - 1] === '-' ? 'retrait' : e.classes[i - 1]) + '">' +
              echapper(m[0]) + '</span>';
      dernier = m.index + m[0].length;
    }
    return html + echapper(texte.slice(dernier));
  }

  function poserStyle() {
    if (document.getElementById('okia-coloration-style')) return;
    var s = document.createElement('style');
    s.id = 'okia-coloration-style';
    s.textContent = [
      '.okia-tk-c { color: #8A877D; font-style: italic; }',
      '.okia-tk-s { color: #3D7A2A; }',
      '.okia-tk-k { color: #B4500F; font-weight: 600; }',
      '.okia-tk-l { color: #9C3F86; }',
      '.okia-tk-n { color: #7B47A8; }',
      '.okia-tk-t { color: #1D6A9E; }',
      '.okia-tk-f { color: #6F5310; }',
      '.okia-tk-p { color: #A0690A; }',
      '.okia-tk-v { color: #1D6A9E; }',
      '.okia-tk-a { color: #8C4A12; }',
      '.okia-tk-m { color: #1D6A9E; }',
      '.okia-tk-ajout { color: #1A7F37; background: rgba(46,160,67,.12); display: inline-block; min-width: 100%; }',
      '.okia-tk-retrait { color: #C2281F; background: rgba(207,34,46,.10); display: inline-block; min-width: 100%; }',
      '@media (prefers-color-scheme: dark) {',
      '  .okia-tk-c { color: #8C9096; }',
      '  .okia-tk-s { color: #A6D189; }',
      '  .okia-tk-k { color: #F5A05A; }',
      '  .okia-tk-l { color: #F4A6D7; }',
      '  .okia-tk-n { color: #C6A0F6; }',
      '  .okia-tk-t, .okia-tk-v, .okia-tk-m { color: #7DC4E4; }',
      '  .okia-tk-f { color: #E5C890; }',
      '  .okia-tk-p, .okia-tk-a { color: #EBA96B; }',
      '  .okia-tk-ajout { color: #8FD69A; background: rgba(46,160,67,.18); }',
      '  .okia-tk-retrait { color: #F59A94; background: rgba(207,34,46,.18); }',
      '}',
      '@media print { .okia-tk-c { color: #6B685F; } }'
    ].join('\n');
    (document.head || document.documentElement).appendChild(s);
  }

  /// Les blocs de code du conteneur, colorés selon leur langage. Rien de plus si c'est déjà fait.
  function poser(conteneur) {
    if (!conteneur || !conteneur.querySelectorAll) return;
    var codes = conteneur.querySelectorAll('pre:not(.mermaid) > code[class*="language-"]:not([data-okia-colore])');
    if (!codes.length) return;
    poserStyle();
    Array.prototype.forEach.call(codes, function (code) {
      var m = /(?:^|\s)language-([^\s]+)/.exec(code.className);
      var famille = m && ALIAS[m[1].toLowerCase()];
      code.setAttribute('data-okia-colore', famille || '-');
      if (!famille || code.children.length) return;
      var texte = code.textContent;
      if (texte.length > 200000) return;   // un très long bloc reste lisible, sans couleurs
      try { code.innerHTML = colorer(texte, famille); } catch (e) { /* le bloc reste tel quel */ }
    });
  }

  window.OKIA_COLORATION = { poser: poser, colorer: colorer, familles: Object.keys(REGLES) };
})();
