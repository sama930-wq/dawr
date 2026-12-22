const $=s=>document.querySelector(s);
let lang="ar";
const modal=$("#modal");
function toast(s){const e=$("#toast");e.textContent=s;e.classList.add("show");setTimeout(()=>e.classList.remove("show"),2500)}
function go(id){document.getElementById(id)?.scrollIntoView({behavior:"smooth"})}
const previewFields=[["org","ticketOrg"],["branch","ticketBranch"],["service","ticketService"]];
function updateTicketPreview(){
  previewFields.forEach(([field,target])=>{
    const source=$("#"+field),output=$("#"+target);
    if(source&&output) output.textContent=source.value.trim()||"لم يتم الاختيار";
  });
  const customer=$("#customer"),name=$("#ticketCustomer");
  if(customer&&name) name.textContent=customer.value.trim()||"اسم العميل هيظهر هنا";
}
previewFields.forEach(([field])=>{
  const source=$("#"+field);
  source?.addEventListener("input",updateTicketPreview);
  source?.addEventListener("change",updateTicketPreview);
});
$("#customer")?.addEventListener("input",updateTicketPreview);
updateTicketPreview();
document.addEventListener("click",e=>{
  const b=e.target.closest("[data-go]");
  if(b) go(b.dataset.go);
  const org=e.target.closest("[data-org]");
  if(org){
    $("#org").value=org.dataset.org;
    updateTicketPreview();
    go("booking");
    toast("تم اختيار "+org.dataset.org+" — اختاري الفرع والخدمة");
  }
});
$("#bookingForm").addEventListener("submit",e=>{
  e.preventDefault();
  updateTicketPreview();
  $("#modalText").textContent="الاسم: "+$("#customer").value+" · المؤسسة: "+$("#org").value+" · الفرع: "+$("#branch").value+" · الخدمة: "+$("#service").value+". دي معاينة فقط؛ لم يتم إنشاء تذكرة أو حجز فعلي.";
  modal.hidden=false;
});
$("#close").onclick=$("#modalDone").onclick=()=>modal.hidden=true;
$("#trackForm").addEventListener("submit",e=>{
  e.preventDefault();
  $("#trackResult").hidden=false;
  $("#trackResult").querySelector("strong").textContent=e.target.querySelector("input").value.toUpperCase();
});
$("#lang").addEventListener("click",()=>{
  lang=lang==="ar"?"en":"ar";
  document.documentElement.lang=lang;
  document.documentElement.dir=lang==="ar"?"rtl":"ltr";
  document.body.classList.toggle("ltr",lang==="en");
  $("#lang").textContent=lang==="ar"?"EN":"عربي";
  const ar={"كيف يعمل؟":"How it works","المؤسسات":"Organizations","تابع تذكرتك":"Track ticket","دورك بقى":"Your turn is","أسهل.":"simpler.","من غير طوابير.":"No more long queues.","احجز دورك الآن":"Book your turn","هتروح أنهي مؤسسة؟":"Choose your organization","حجز دور جديد":"New booking"};
  document.querySelectorAll("nav a,.hero h1,.hero-actions button,.section-title h2,.booking-info h2").forEach(el=>{
    if(!el.dataset.ar)el.dataset.ar=el.textContent;
    el.textContent=lang==="en"?(ar[el.dataset.ar]||el.dataset.ar):el.dataset.ar;
  });
  toast(lang==="en"?"English preview enabled":"تم تفعيل المعاينة العربية");
});
