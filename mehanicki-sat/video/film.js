// Filmski režim: kadrovi, svjetlosna dramaturgija, dubinska oštrina i završna obrada slike.
// Učitava ga video/render.js u stranicu index.html; svaki kadar ovisi samo o vremenu T.
import * as THREE from 'three';
import { Pass, FullScreenQuad } from 'three/addons/postprocessing/Pass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';

const { stanje, cam, FX, ID, sat0, kam, scena, skladatelj, pozadina, prah, pod, dijelovi, renderer } = window.sat;
export const TRAJANJE = 41;
const DEG = Math.PI / 180, clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), smooth = t => (t = clamp(t), t * t * (3 - 2 * t));

/* ── Scenarij ── [vrijeme, rastavljenost] */
const P = [[0, 1], [1.8, 1], [8.8, .10], [10.4, 0], [17.4, 0], [23.6, 1], [27.6, 1], [34.2, .10], [35.8, 0], [41, 0]];
// [vrijeme, azimut°, elevacija, zum, težina fokusa, otvor blende]
const K = [
  [0, 104, .10, .40, .85, 1.5], [1.8, 113, .16, .52, .6, 1.2], [5, 140, .26, .93, 0, .5], [8.8, 176, .20, .72, 0, .5], [10.5, 186, .14, .56, .45, .7], [12.9, 200, .10, .30, 1, 1.0],
  [15.6, 326, .16, .72, 0, .8], [17.4, 342, .20, .82, 0, .6], [20.4, 376, .24, .93, 0, .4], [23.6, 410, .22, 1, 0, .25], [27.6, 446, .18, 1, 0, .25], [31, 488, .26, .93, 0, .45],
  [34.2, 534, .20, .72, 0, .5], [36, 556, .15, .56, .3, .7], [38.4, 683, .18, .70, 0, .7], [41, 700, .14, .60, 0, .7]];
function linear(tab, t) { let i = 0; while (i < tab.length - 2 && t >= tab[i + 1][0]) i++; const [a, x] = tab[i], [b, y] = tab[i + 1]; return x + (y - x) * clamp((t - a) / (b - a)); }
function spline(tab, t, c) { // monotona Hermiteova krivulja: bez prebačaja između ključnih kadrova
  let i = 0; while (i < tab.length - 2 && t >= tab[i + 1][0]) i++;
  const g = j => (tab[j + 1][c] - tab[j][c]) / (tab[j + 1][0] - tab[j][0]), m = j => { if (j <= 0 || j >= tab.length - 1) return j <= 0 ? g(0) * .6 : g(tab.length - 2) * .5; const a = g(j - 1), b = g(j); return a * b <= 0 ? 0 : 2 * a * b / (a + b); };
  const h = tab[i + 1][0] - tab[i][0], s = clamp((t - tab[i][0]) / h), s2 = s * s, s3 = s2 * s;
  return tab[i][c] * (2 * s3 - 3 * s2 + 1) + m(i) * h * (s3 - 2 * s2 + s) + tab[i + 1][c] * (3 * s2 - 2 * s3) + m(i + 1) * h * (s3 - s2);
}

/* ── Dubinska oštrina (gather uz krug konfuzije) ── */
class Dof extends Pass {
  constructor() {
    super(); this.dub = new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType, format: THREE.RGBAFormat, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter });
    this.zm = new THREE.ShaderMaterial({ side: THREE.DoubleSide, vertexShader: 'varying float z;void main(){vec4 m=modelViewMatrix*vec4(position,1.);z=-m.z;gl_Position=projectionMatrix*m;}', fragmentShader: 'varying float z;void main(){gl_FragColor=vec4(z,0.,0.,1.);}' });
    this.m = new THREE.ShaderMaterial({ uniforms: { t: { value: null }, d: { value: this.dub.texture }, r: { value: new THREE.Vector2 }, f: { value: 100 }, a: { value: 1 } }, vertexShader: 'varying vec2 u;void main(){u=uv;gl_Position=vec4(position.xy,0.,1.);}',
      fragmentShader: `varying vec2 u;uniform sampler2D t,d;uniform vec2 r;uniform float f,a;const float R=12.;
      float coc(float z){float s=r.y/1080.;return clamp(a*40.*(z-f)/z,-R,R)*s;}
      void main(){float z0=texture2D(d,u).r,c0=z0>800.?0.:abs(coc(z0)),mx=R*r.y/1080.;vec3 s=texture2D(t,u).rgb;float w=1.;
       if(a>.01)for(int i=1;i<80;i++){float q=sqrt(float(i)/79.)*mx,g=float(i)*2.39996323;vec2 p=u+vec2(cos(g),sin(g))*q/r;float z=texture2D(d,p).r,c=abs(coc(z));if(z>800.)c=c0;else if(z>z0)c=min(c,c0*2.); // prazna pozadina je već meka: ne zamućuje se i ne širi rubove predmeta
        
        float k=smoothstep(q-.7,q+.7,c);s+=mix(s/w,min(texture2D(t,p).rgb,vec3(4.)),k);w+=1.;}
       gl_FragColor=vec4(s/w,1.);}` });
    this.q = new FullScreenQuad(this.m);
  }
  setSize(w, h) { this.dub.setSize(w, h); this.m.uniforms.r.value.set(w, h); }
  render(ren, pisi, citaj) {
    const sakrij = [pozadina, prah, pod, ID.staklo.grupa], v = sakrij.map(o => o.visible); sakrij.forEach(o => o.visible = false);
    const staklo = ID.poklopac.mreze.filter(m => m.material.transparent); staklo.forEach(m => m.visible = false);
    const c = ren.getClearColor(new THREE.Color), ca = ren.getClearAlpha(), sj = ren.shadowMap.autoUpdate; ren.shadowMap.autoUpdate = false; ren.setClearColor(new THREE.Color(900, 0, 0), 1); scena.overrideMaterial = this.zm; ren.setRenderTarget(this.dub); ren.clear(); ren.render(scena, kam);
    scena.overrideMaterial = null; ren.setClearColor(c, ca); ren.shadowMap.autoUpdate = sj; sakrij.forEach((o, i) => o.visible = v[i]); staklo.forEach(m => m.visible = true);
    this.m.uniforms.t.value = citaj.texture; ren.setRenderTarget(this.renderToScreen ? null : pisi); this.q.render(ren);
  }
}
const dof = new Dof, zavrsna = new ShaderPass({ uniforms: { tDiffuse: { value: null }, n: { value: 0 }, k: { value: 1 } }, vertexShader: 'varying vec2 u;void main(){u=uv;gl_Position=vec4(position.xy,0.,1.);}',
  fragmentShader: `varying vec2 u;uniform sampler2D tDiffuse;uniform float n,k;float h(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
  void main(){vec2 q=u-.5;float d=dot(q,q);vec2 o=q*d*.0055;vec3 c=vec3(texture2D(tDiffuse,u-o).r,texture2D(tDiffuse,u).g,texture2D(tDiffuse,u+o).b);
   c=mix(c,c*c*(3.-2.*c),.28);c*=mix(1.,.62,smoothstep(.12,.52,d));c=c*vec3(1.01,1.,.985)+vec3(0.,.002,.006);c+=(h(u*vec2(1931.,1087.)+n)-.5)*.014;gl_FragColor=vec4(c*k,1.);}` });

const css = document.createElement('style'); css.textContent = 'header,#info,#load{display:none!important}#bar{top:100%!important;bottom:auto!important;visibility:hidden}#labels button{font-size:18px!important;line-height:27px!important;padding:0 10px!important;transition:none}'; document.head.append(css);
window.requestAnimationFrame = () => 0;
Object.assign(stanje, { fiksno: 1, igra: false, autoKam: false, nazivi: true, natV: 1.35, natK: 0 }); cam.ciljAz = null; cam.vaz = cam.vel = 0;
FX.bloom = .16; skladatelj.insertPass(dof, 1); skladatelj.addPass(zavrsna); window.sat.velicina();
const POC = new Date(2025, 0, 1, 10, 8, 22).getTime(), fokus = new THREE.Vector3, pom = new THREE.Vector3; let T = 0; sat0.sada = () => new Date(POC + T * 1000);

export function kadar(broj, fps, crtaj) {
  T = broj / fps; stanje.p = linear(P, T); const c = i => spline(K, T, i);
  cam.az = c(1) * DEG; cam.el = c(2); cam.zum = cam.zumC = c(3); cam.tezina = clamp(c(4));
  const id = T < 6 ? 'cetvrti' : 'balans', d = ID[id]; fokus.set(d.os[0], d.os[1], (d.kutija.min.z + d.kutija.max.z) / 2).add(d.grupa.position); cam.fokus = fokus;
  if (T < 6) fokus.z += (1.8 - T) * 7; // klizanje uz red zupčanika na početku
  stanje.natK = smooth((T - 23.5) / .7) * smooth((27.7 - T) / .6);
  FX.svjetlo = (.0 + smooth((T - .2) / 2.2)) * 1; const k = smooth(T / .7) * smooth((TRAJANJE - .15 - T) / 1.1);
  window.sat.kadar(1 / fps, false);
  if (!crtaj) return; // brzo premotavanje: stanje mehanizma ostaje točno i bez iscrtavanja
  const smjer = kam.getWorldDirection(pom), z = v => v.clone().sub(kam.position).dot(smjer), sredina = new THREE.Vector3(0, 0, stanje.p > 0 ? -14 * stanje.p : (Math.cos(cam.az) > 0 ? 2 : -7));
  dof.m.uniforms.f.value = z(sredina) * (1 - cam.tezina) + z(fokus) * cam.tezina; dof.m.uniforms.a.value = c(5); zavrsna.uniforms.n.value = (broj * .6180339) % 1 * 7; zavrsna.uniforms.k.value = k;
  skladatelj.render(1 / fps); renderer.getContext().finish();
}
