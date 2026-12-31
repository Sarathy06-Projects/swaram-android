const {chromium}=require('../../Swaram Website/node_modules/playwright-core')
const {spawn,execFileSync}=require('child_process'),fs=require('fs'),{once}=require('events')
process.chdir(__dirname)
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true})
 try{
 const p=await b.newPage()
 await p.route('http://film.local/**',route=>route.fulfill({path:'..'+new URL(route.request().url()).pathname}))
 await p.goto('http://film.local/media/film.html')
 await p.evaluate(()=>ready)
 const frame=async t=>Buffer.from(await p.evaluate(t=>draw(t),t),'base64')
 if(process.argv.includes('--preview')){
 for(let t of [1.6,5.3,8,10.6,13.8,17.2,20.8])fs.writeFileSync('frame'+t+'.jpg',await frame(t))
 return
 }
 const ff=execFileSync('python',['-c','import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())']).toString().trim()
 const enc=spawn(ff,['-loglevel','error','-y','-f','image2pipe','-vcodec','mjpeg','-framerate','30','-i','-','-vf','scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:v','libx264','-crf','16','-preset','veryfast','-movflags','+faststart','Swaram.mp4'],{stdio:['pipe','inherit','inherit']})
 const done=once(enc,'close')
 for(let i=0;i<660;i++)if(!enc.stdin.write(await frame(i/30)))await once(enc.stdin,'drain')
 enc.stdin.end()
 if((await done)[0])throw Error('encoding failed')
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
