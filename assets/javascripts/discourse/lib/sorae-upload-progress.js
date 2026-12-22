// Upload progress measures the actual request body (including base64 and multipart overhead).
export function uploadWeighing(url, payload, onProgress) {
  return new Promise((resolve,reject)=>{
    const csrf=document.querySelector('meta[name="csrf-token"]')?.content;
    if (!csrf) { reject(new Error("Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.")); return; }
    const xhr=new XMLHttpRequest();
    const body=new FormData();
    for (const [key,value] of Object.entries(payload)) { body.append(key,value ?? ""); }
    let lastTime=performance.now(), lastBytes=0, speed=0;
    xhr.upload.onprogress=(e)=>{
      const now=performance.now(), seconds=(now-lastTime)/1000;
      if(seconds>=0.2 || e.loaded===e.total){
        const sample=(e.loaded-lastBytes)/Math.max(seconds,0.001);
        speed=speed ? speed*0.65+sample*0.35 : sample;
        lastTime=now;lastBytes=e.loaded;
      }
      onProgress({stage:"upload",loaded:e.loaded,total:e.lengthComputable?e.total:0,speed});
    };
    xhr.upload.onload=()=>onProgress({stage:"processing"});
    xhr.onload=()=>{
      let result;
      try {result=JSON.parse(xhr.responseText);}catch{ /* non-JSON error */ }
      if(xhr.status>=200 && xhr.status<300 && result?.success===true){onProgress({stage:"done"});resolve(result);}
      else {const error=new Error(result?.errors?.join(". ") || "Máy chủ chưa xác nhận kết quả. Hãy thử lại.");error.definitive=xhr.status===422 && Boolean(result?.errors);reject(error);}
    };
    xhr.onerror=()=>reject(new Error("Mất kết nối. Dữ liệu và ảnh vẫn được giữ; hãy thử lại."));
    xhr.ontimeout=()=>reject(new Error("Máy chủ phản hồi quá lâu. Hãy thử lại với cùng yêu cầu."));
    xhr.open("POST",url);
    xhr.timeout=180000;
    xhr.setRequestHeader("X-CSRF-Token",csrf);
    xhr.setRequestHeader("X-Requested-With","XMLHttpRequest");
    xhr.setRequestHeader("Accept","application/json");
    onProgress({stage:"upload",loaded:0,total:0,speed:0});
    xhr.send(body);
  });
}
