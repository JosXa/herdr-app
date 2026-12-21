fn spin(v: vec2f, a: f32) -> vec2f {
    return v*cos(a)+vec2f(-v.y,v.x)*sin(a);
}

fn reach(t: f32, lead: bool) -> vec2f {
    let b = select(2.0*t+1.6+0.38*sin(3.0*t),3.0*t+0.42*sin(t),lead);
    let lift = select(0.7,1.0,lead);
    return vec2f(select(1.0,-1.0,lead)*(10.5*sin(b)+4.0*sin(t+0.9)),
                 7.5*cos(b-0.42)+3.6*sin(2.0*t+1.0))*lift;
}

fn feel(t: f32, lead: bool, far: bool) -> f32 {
    if lead {
        return select(0.126*sin(2.0*t+0.8)+0.065*sin(5.0*t-0.5),
                      0.118*sin(3.0*t-0.8)+0.077*cos(t+1.0)-0.125*pow(max(0.0,cos(2.0*t+1.6)),12.0),far);
    }
    return select(0.143*cos(3.0*t+1.2)+0.076*sin(5.0*t),
                  0.154*sin(2.0*t-1.6)-0.061*cos(4.0*t),far);
}

fn bead(p: vec2f, age: f32, size: f32) -> f32 {
    let drop = max(age-0.74,0.0);
    let q = (p-vec2f(0.0,4.0*age+4950.0*drop*drop))/vec2f(size,1.0+2.3*age+drop*68.0);
    return (1.0-smoothstep(0.05,1.0,length(q)))*smoothstep(0.0,0.66,age)*(1.0-smoothstep(0.885,0.97,age));
}

fn snail(p: vec2f, t: f32, lead: bool, uv: vec2f, unit: vec2f, base: vec3f) -> vec3f {
    let center = select(vec2f(2358,880),vec2f(806,854),lead);
    let away = select(1.0,-1.0,lead);
    let strength = select(smoothstep(2270.0,2332.0,p.x)*(1.0-smoothstep(913.0,968.0,p.y)),
                          (1.0-smoothstep(830.0,969.0,p.x))*(1.0-smoothstep(935.0,1025.0,p.y)),lead);
    let motion = reach(t,lead);
    let chin = select(vec2f(2379,930),vec2f(767,940),lead);
    let jaw = vec2f(2.4*sin(5.0*t),4.4*cos(4.0*t+away))*(1.0-smoothstep(3.0,36.0,distance(chin,p-motion)));
    let q = p-motion*strength-jaw;
    let skin = textureSampleLevel(layer,smp,uv,0.0);
    let cut = select(smoothstep(2276.0,2300.0,p.x)*(1.0-smoothstep(955.0,966.0,p.y)),
                     (1.0-smoothstep(944.0,971.0,p.x))*(1.0-smoothstep(1017.0,1032.0,p.y)),lead);
    var paintColor = vec3f(0);
    var total = 0.0;
    var dew = 0.0;
    for (var i=0; i<2; i++) {
        let far = i==0;
        let pivot = center+vec2f(away*select(-17.0,17.0,far)*select(0.65,1.0,lead),0.0);
        let r = q-pivot;
        let angle = feel(t,lead,far);
        let flex = smoothstep(0.0,select(84.0,134.0,lead),length(r));
        let s = pivot+spin(r,-angle*flex);
        let axis = away*(s.x-center.x)+(s.y-center.y)*select(0.43,0.70,lead);
        let side = smoothstep(-3.0,3.0,axis);
        let root = smoothstep(-12.0,8.0,center.y-q.y);
        let pos = mix(q,s,root);
        let st = uv+(pos-p)*unit;
        let coverage = textureSampleLevel(layer,smp,st,0.0).a;
        let eye = textureSampleLevel(plate,smp,st,0.0).rgb;
        let weight = select(1.0,side*root,far);
        let behind = select(mix(1.0,1.0-side,root),1.0,far);
        paintColor += eye*weight*behind*coverage;
        total += weight*behind*coverage;
        if far {
            let tip = select(vec2f(2429,811),vec2f(667,768),lead);
            let origin = pivot+spin(tip-pivot,angle)+motion;
            dew += bead(p-origin,fract(t*0.159154943*select(4.0,5.0,lead)+0.3),1.65);
        }
    }
    dew += bead(q-chin,fract(t*0.159154943*select(6.0,4.0,lead)+0.69),1.6);
    let silhouette = paintColor/max(total,1.0)+skin.rgb*max(0.0,1.0-total);
    let collar = select(smoothstep(2275.0,2302.0,p.x),1.0-smoothstep(893.0,915.0,p.x)*(1.0-smoothstep(850.0,869.0,p.y)),lead);
    let edge = select(974.0,1036.0,lead);
    let subject = max(smoothstep(0.0,0.07,max(skin.a,total)),max(1.0-smoothstep(4.0,8.0,abs(p.x-chin.x)),1.0-smoothstep(790.0,817.0,p.y)));
    return mix(base,silhouette,cut*collar*subject)+vec3f(0.43,0.51,0.57)*dew*smoothstep(0.0,28.0,edge-p.y);
}

fn silhouetteOval(p: vec2f, size: vec2f) -> f32 {
    return 1.0-smoothstep(0.74,1.23,length(p/size));
}

fn villager(p: vec2f, age: f32, scale: f32) -> f32 {
    let pause = select(0.63,0.37,scale<0.9);
    let travel = smoothstep(0.0,0.36,age)*pause+smoothstep(0.59,1.0,age)*(1.0-pause);
    let walk = travel*112.0-56.0;
    let head = p/scale-vec2f(walk,8.0+1.15*cos(0.46*walk)+1.4*sin(15.0*age));
    let ear = spin(head,0.21*sin(age*12.0));
    let left = silhouetteOval(spin(ear+vec2f(3.1,10.0),-0.31+0.18*sin(age*27.0)),vec2f(2.1,7.9));
    let right = silhouetteOval(spin(ear-vec2f(1.7,-10.0),0.19),vec2f(2.3,7.0));
    let face = silhouetteOval(head,vec2f(6.6,6.1));
    let nose = silhouetteOval(head-vec2f(5.1,1.9),vec2f(3.2,2.7));
    let body = silhouetteOval(head-vec2f(-2.0,17.0),vec2f(9.8,15.2));
    return max(max(max(left,right),max(face,nose)),body);
}

fn hearthShadow(q: vec2f, phase: f32, rgb: vec3f) -> vec3f {
    let lower = q.y>718.0;
    let rear = q.x>1600.0;
    let center = select(select(vec2f(1194.5,595),vec2f(2096,649),rear),vec2f(1169,814),lower);
    let offset = q-center;
    let radius = select(select(24.0,22.0,rear),33.5,lower);
    let pane = vec2f(offset.x,offset.y*0.94);
    let glass = (1.0-smoothstep(radius-1.0,radius+1.0,length(pane)))*smoothstep(0.21,0.56,rgb.r);
    if glass<0.001 {
        return rgb;
    }
    let time = fract(phase+select(select(0.59,0.81,rear),0.04,lower));
    let local = vec2f(select(-1.0,1.0,lower)*offset.x,offset.y)*33.5/radius;
    let passer = villager(local,time*2.7,1.0);
    let child = villager(local+vec2f(0,-8),fract(time+0.94)*2.65,0.79);
    let shadow = max(passer,select(0.0,child,lower));
    return rgb*(1.0-vec3f(0.73,0.79,0.82)*glass*shadow);
}

fn sway(p: vec2f,t: f32) -> vec2f {
    let weight = smoothstep(800.0,1560.0,p.x);
    let gust = sin(2.0*t-p.x*0.0026)+0.4*cos(5.0*t-p.x*0.005);
    return weight*vec2f(5.8*gust,5.6*gust+1.6*sin(6.0*t-p.y*0.008));
}

fn shed(p: vec2f,uv: vec2f,unit: vec2f,d: vec2f,t: f32,phase: f32,rgb: vec3f) -> vec3f {
    let tip = p.x>1539.0;
    let start = select(vec2f(1507.4,243.5),vec2f(1570.1,244.0),tip);
    let count = select(5.0,4.0,tip);
    let age = fract(phase*count+select(0.67,0.23,tip));
    let free = max(0.0,age-0.83)*24.0/count;
    let release = start+sway(start,t-free*0.261799388);
    let size = 0.18+0.82*smoothstep(0.0,0.82,age);
    let center = release+vec2f(0.0,9.0*(size-1.0)+750.0*free*free);
    let local = (p-center)/vec2f(size,size+free*2.7);
    let under = textureSampleLevel(layer,smp,uv-d*unit,0.0);
    var color = mix(rgb,under.rgb,under.a);
    if abs(local.x)<7.0 && abs(local.y)<12.0 {
        let st = uv+(start+local-p)*unit;
        let alpha = textureSampleLevel(layer,smp,st,0.0).a;
        let drop = textureSampleLevel(plate,smp,st,0.0).rgb;
        color = mix(color,drop,alpha*smoothstep(0.0,0.17,age)*(1.0-smoothstep(0.36,0.53,free)));
    }
    return color;
}

fn ring(p: vec2f,age: f32) -> f32 {
    let r = length(p*vec2f(1.0,4.15));
    let edge = (r-37.0*sqrt(age))*0.35;
    let front = max(0.0,1.0-abs(edge))-0.46*max(0.0,1.0-abs(edge+1.0));
    let follow = max(0.0,1.0-abs(edge+2.6))*smoothstep(0.1,0.25,age);
    return (front+0.56*follow)*smoothstep(0.0,0.035,age)*(1.0-smoothstep(0.18,1.0,age));
}

fn rain(p: vec2f, phase: f32) -> f32 {
    let tile = vec2f(p.x-0.013*p.y,p.y)/vec2f(29.0,194.0);
    let k = floor(tile.x);
    let seed = fract(k*0.618034+0.42);
    let cycle = floor(37.0+19.0*seed);
    let row = tile.y-phase*cycle;
    let id = k+(floor(row)-floor(floor(row)/cycle)*cycle)*128.0;
    let a = fract(vec3f(id)*vec3f(0.1031,0.11369,0.13787));
    let b = a+dot(a,a.yzx+19.19);
    let h = fract((b.xx+b.yz)*b.zy);
    let q = (vec2f(fract(tile.x),fract(row))-0.12-0.76*h)*vec2f(27.0,9.0);
    return max(0.0,1.0-dot(q,q))*(0.14+0.86*seed);
}

fn carry(p: vec2f, t: f32, rig: vec4f) -> vec2f {
    var d = vec2f(0);
    if rig.x+rig.y>0.0 {
        let a = 3.0*t+0.42*sin(t)-1.15;
        let b = 2.0*t+0.38*sin(3.0*t)+0.48;
        let r = p-vec2f(1250,970);
        let s = p-vec2f(2100,936);
        d += rig.x*(vec2f(2.6*sin(a),3.45*cos(a)-0.8*cos(2.0*a))+vec2f(-r.y,r.x)*0.0048*sin(a-0.5));
        d += rig.y*(vec2f(-2.2*sin(b),2.6*cos(b)-0.6*cos(2.0*b))+vec2f(-s.y,s.x)*0.005*cos(b));
    }
    return d;
}

fn sheet(pixel: vec2f) -> vec4f {
    return textureSampleLevel(detail,smp,pixel/vec2f(1920,2144),0.0);
}

fn frame(index: f32, tile: vec2f, size: vec2f, top: f32) -> vec4f {
    let i = (index-12.0*floor(index/12.0));
    let q = clamp(tile,vec2f(0.5),size-0.5);
    return sheet(vec2f(i*size.x,top+floor(index/12.0)*size.y)+q);
}

fn pose(f: f32, tile: vec2f, size: vec2f, top: f32, count: f32) -> vec4f {
    let a = floor(f);
    let b = select(a+1.0,0.0,a+1.0>=count);
    return mix(frame(a,tile,size,top),frame(min(b,count-1.0),tile,size,top),f-a);
}

fn swing(t: f32) -> f32 {
    return 0.087*sin(6.0*t-0.6)+0.046*sin(3.0*t+1.7);
}

fn chime(p: vec2f, uv: vec2f, unit: vec2f, d: vec2f, t: f32, rgb: vec3f) -> vec3f {
    let under = textureSampleLevel(layer,smp,uv-d*unit,0.0);
    var color = mix(rgb,under.rgb,under.a);
    let hook = vec2f(1752,851);
    let q = hook+spin(p-hook,-swing(t));
    let tile = q-vec2f(1752.15,882.0)+vec2f(44,12);
    if all(tile>vec2f(0)) && all(tile<vec2f(88,80)) {
        let pitch = -0.07+0.31*sin(6.0*t+0.9)+0.05*sin(3.0*t-0.4);
        let f = clamp((pitch+0.63)/0.99*71.0,0.0,70.999);
        let a = floor(f);
        let bell = mix(frame(a,tile,vec2f(88,80),1664.0),frame(a+1.0,tile,vec2f(88,80),1664.0),f-a);
        color = bell.rgb+color*(1.0-bell.a);
    }
    return color;
}

fn deck(x: f32) -> f32 {
    return 851.0-7.9e-4*(x-1765.0)*(x-1765.0);
}

fn courier(p: vec2f, d: vec2f, t: f32, steps: f32, walkX: f32, dip: f32, rgb: vec3f) -> vec3f {
    let scale = 0.75;
    let footY = deck(walkX)+dip;
    let rig = textureSampleLevel(field,smp,(vec2f(walkX,footY)+vec2f(0,272))/vec2f(3840,2160),0.0);
    let foot = vec2f(walkX,footY)+carry(vec2f(walkX,footY),t,rig);
    let cycle = fract(steps);
    let w = cycle*6.28318530718;
    let lampModel = vec2f(14.5+1.6*sin(w)+2.35*sin(w-0.73),-18.0+1.65*cos(2.0*w));
    let lamp = foot+lampModel*scale;
    let reach = distance(p,lamp);
    let warmth = max(0.0,rgb.r-rgb.b*0.9);
    var color = rgb*(1.0+vec3f(1.5,0.82,0.3)*exp(-reach*reach/1800.0)*smoothstep(0.0,0.06,warmth)*0.9);
    let tile = (p-foot)/scale+vec2f(46,83);
    if all(tile>vec2f(0)) && all(tile<vec2f(104,96)) {
        let body = pose(cycle*72.0,tile,vec2f(104,96),1084.0,72.0);
        let fence = p-d-vec2f(1540,740);
        let rail = select(0.0,sheet(vec2f(1248,1084)+clamp(fence,vec2f(0.5),vec2f(419.5,135.5))).r,fence.y<136.0);
        let hidden = smoothstep(1550.0,1558.0,p.x)*(1.0-smoothstep(1908.0,1916.0,p.x));
        let cover = (1.0-rail)*hidden;
        color = body.rgb*cover+color*(1.0-body.a*cover);
    }
    return color+vec3f(0.11,0.055,0.014)*exp(-reach*reach/220.0);
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let wide = textureDimensions(plate).x==3840u;
    let extent = select(vec2f(3319,2160),vec2f(3840,1616),wide);
    let unit = 1.0/extent;
    let p = uv*extent+select(vec2f(260.5,-272),vec2f(0),wide);
    let phase = fract(seconds/24.0);
    let t = phase*6.28318530718;
    let st = (p+vec2f(0,272))/vec2f(3840,2160);
    let rig = textureSampleLevel(field,smp,st,0.0);
    let fine = textureSampleLevel(detail,smp,st*vec2f(1.0,1080.0/2144.0),0.0);
    let stride = (seconds-2.0)/20.0;
    let walking = stride>0.0 && stride<1.0;
    let steps = stride*16.0;
    let walkX = 1520.0+steps*24.0;
    let dip = select(0.0,2.4*sin(3.14159265*clamp((walkX-1550.0)/380.0,0.0,1.0)),walking);
    var d = carry(p,t,rig);
    if dip>0.0 && rig.x+rig.y>0.0 && p.y>790.0 && p.y<880.0 {
        d.y += dip*exp(-pow((p.x-walkX)/75.0,2.0))*min(rig.x+rig.y,1.0);
    }
    if rig.z>0.0 {
        let wave = select(4.0*t-p.x*0.032,5.0*t+p.x*0.024,p.x<1750.0);
        d += rig.z*vec2f(3.6*sin(wave),2.55*cos(wave)-0.65*cos(wave*2.0));
    }
    if fine.r>0.0 {
        if p.x<1200.0 {
            let v = p-vec2f(947,644);
            d += fine.r*(spin(v,0.071*sin(7.0*t)+0.047*cos(4.0*t))-v);
        } else if p.y>800.0 {
            let v = p-vec2f(1752,851);
            d += fine.r*(spin(v,swing(t))-v);
        } else {
            let hem = smoothstep(695.0,774.0,p.y+0.002*(p.x-1766.0)*(p.x-1766.0));
            d += fine.r*hem*vec2f(4.8*sin(5.0*t-0.026*p.x)+2.6*sin(8.0*t-0.04*p.y),2.1*cos(7.0*t-p.x*0.05));
        }
    }
    if fine.g>0.0 {
        if p.x>2400.0 {
            let size = select(1.0,0.54,p.x>2890.0);
            let angle = select(4.0,3.0,p.x>2890.0)*t+p.x*0.014;
            d += fine.g*size*vec2f(3.7*sin(angle),3.1*cos(angle+sin(t)));
        } else if p.y<400.0 {
            d += fine.g*sway(p,t);
        } else if p.y<940.0 {
            d += fine.g*smoothstep(500.0,657.0,p.x)*vec2f(3.2*sin(4.0*t),4.3*sin(4.0*t+0.8)+1.4*cos(9.0*t));
        } else {
            d += fine.g*(1.0-smoothstep(985.0,1100.0,p.y))*vec2f(3.0*cos(3.0*t+1.6)+1.1*sin(6.0*t),1.2*sin(3.0*t));
        }
    }
    if fine.a>0.0 {
        let h = select(529.0,461.0,p.x<1600.0)-p.y;
        let waft = smoothstep(0.0,100.0,h);
        d += fine.a*waft*vec2f(14.0*sin(3.0*t-0.032*h)+5.0*sin(6.0*t-0.081*h),6.0*cos(4.0*t-0.06*h));
    }
    if rig.a>0.0 {
        d += rig.a*vec2f(3.4*sin(11.0*t+p.y*0.42)+1.4*cos(16.0*t+p.x*0.11),0.9*cos(9.0*t+p.y*0.32+p.x*0.05));
    }
    var rgb = textureSampleLevel(plate,smp,uv-d*unit,0.0).rgb;
    if all(p>vec2f(1480,202)) && all(p<vec2f(1600,515)) {
        rgb = shed(p,uv,unit,d,t,phase,rgb);
    }
    if all(p>vec2f(1700,870)) && all(p<vec2f(1806,968)) {
        rgb = chime(p,uv,unit,d,t,rgb);
    }
    if walking && all(p>vec2f(walkX-50.0,730.0)) && all(p<vec2f(walkX+60.0,900.0)) {
        rgb = courier(p,d,t,steps,walkX,dip,rgb);
    }
    if rig.a>0.0 {
        let ripple = ring(p-vec2f(952,1112),fract(phase*11.0+0.34))
                   +ring(p-vec2f(892,1090),fract(phase*7.0+0.64))
                   +ring(p-vec2f(1045,1098),fract(phase*9.0))
                   +ring(p-vec2f(1551,1081),fract(phase*10.0+0.74))
                   +ring(p-vec2f(1907,1033),fract(phase*13.0+0.18));
        rgb += vec3f(0.28,0.205,0.126)*ripple*rig.a;
    }
    if fine.b>0.0 {
        let flow = fract(phase*24.0+p.x*0.008);
        let step = vec2f(-2.5,17.0)*unit;
        let first = textureSampleLevel(plate,smp,uv-flow*step,0.0).rgb;
        let next = textureSampleLevel(plate,smp,uv+(1.0-flow)*step,0.0).rgb;
        rgb = mix(rgb,mix(first,next,smoothstep(0.0,1.0,flow)),fine.b*0.76);
    }
    if all(p>vec2f(580,667)) && all(p<vec2f(974,1036)) {
        rgb = snail(p,t,true,uv,unit,rgb);
    }
    if all(p>vec2f(2268,760)) && all(p<vec2f(2490,974)) {
        rgb = snail(p,t,false,uv,unit,rgb);
    }
    if rgb.r>rgb.b*1.35 && p.y>480.0 && p.y<1190.0 {
        rgb = hearthShadow(p-d,phase,rgb);
        let hearth = (p.x-d.x)*0.008+(p.y-d.y)*0.006;
        let fire = 0.083*sin(5.0*t+hearth)+0.046*sin(13.0*t+2.4*hearth)+0.028*sin(23.0*t+hearth);
        rgb += max(0.0,rgb.r-rgb.b*1.35)*fire*vec3f(0.95,0.68,0.34);
    }
    let mist = rain(p,phase)*0.064+rain(p*1.63+vec2f(19,81),phase)*0.041;
    return rgb+mist*vec3f(0.66,0.8,1.0);
}
