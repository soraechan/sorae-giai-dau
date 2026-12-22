// Pure transport unit test with mocked XHR. No network/R2/Safari.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const source = await readFile(new URL("../assets/javascripts/discourse/lib/sorae-upload-progress.js", import.meta.url),"utf8");
const {uploadWeighing} = await import("data:text/javascript;base64,"+Buffer.from(source).toString("base64"));
globalThis.document = {querySelector:()=>({content:"test-csrf"})};
let scenario="success", sent;
globalThis.XMLHttpRequest=class{
  upload={}; headers={};
  open(method,url){assert.equal(method,"POST");assert.equal(url,"/weigh");}
  setRequestHeader(k,v){this.headers[k]=v;}
  send(body){sent=Object.fromEntries(body);assert.equal(this.headers["X-CSRF-Token"],"test-csrf");
    this.upload.onprogress({loaded:32,total:100,lengthComputable:true});this.upload.onload();
    if(scenario==="network") this.onerror();
    else {this.status=scenario==="validation"?422:200;this.responseText=scenario==="validation"?'{"errors":["Không hợp lệ"]}':'{"success":true}';this.onload();}
  }
};
const events=[];
const payload={seat:1,photo_data:"test",request_key:"test-request-key-1234"};
await uploadWeighing("/weigh",payload,e=>events.push(e));
assert.deepEqual(events.map(e=>e.stage),["upload","upload","processing","done"]);
assert.equal(events[1].loaded,32);assert.equal(sent.request_key,payload.request_key);
scenario="network";await assert.rejects(uploadWeighing("/weigh",payload,()=>{}),/Mất kết nối/);
scenario="validation";await assert.rejects(uploadWeighing("/weigh",payload,()=>{}),e=>e.definitive===true);
console.log("PASS: mocked XHR progress, server acknowledgement, network failure, validation response, request key.");
