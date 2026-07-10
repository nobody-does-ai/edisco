

function AddHiddenFormElement(form, name, value) {
  var hiddenField = document.createElement("input");
  hiddenField.setAttribute("type", "hidden");
  hiddenField.setAttribute("name", name);
  hiddenField.setAttribute("value", value);
  form.appendChild(hiddenField);
}

function LaunchSearch(sPartialQueryString, bNodeSelectorHidden, bUseSSL, sbxNodeControl) {
  baseURL = document.location.href.replace("default.aspx", "");
  baseURL = baseURL.replace("#MainContent", "");


  if(bUseSSL)
    baseURL = baseURL.replace("http://","https://");
  else
    baseURL = baseURL.replace("https://","http://");

  if (bNodeSelectorHidden == false) {
    if (sbxNodeControl.value != "") {

      var selectedIndex = sbxNodeControl.selectedIndex;

      var form = document.createElement("form");
      form.setAttribute("method", "post");
      form.setAttribute("action", baseURL + sPartialQueryString);

      AddHiddenFormElement(form, "NodeID", sbxNodeControl.value);
      AddHiddenFormElement(form, "NodeDesc", sbxNodeControl.options[selectedIndex].text);

      document.body.appendChild(form);
      form.submit();

      return false;
    } else {
      window.alert("Please select a location.");
    }
  } else {
    document.location.href = baseURL + sPartialQueryString;
  }
}    

function LocationChange(sbxNodeControl) 
{
  if (sbxNodeControl != null) 
  {
    var locationCount = sbxNodeControl.options.length;
    var locationIndex = sbxNodeControl.selectedIndex;
    var i;

    // If the first value is a null string, then the option was set to have an initial blank value.
    // so there is one extra value in the dropdown than there are divOption sections.
    if (sbxNodeControl.options[0].value == "")
    {
      locationCount--;
    }

    for(i=0; i<locationCount; i++) 
    {
      if( locationIndex == i )
        document.getElementById("divOption" + (i+1)).style.display = "block";
      else
        document.getElementById("divOption" + (i+1)).style.display = "none";
    }
  }
}

function UpdateSearchCombo(sNodeString)    
{
  var controlElem = document.getElementById("sbxControlID2");

  if (controlElem != null)
  {
    controlElem.SelectedValue = sNodeString;

    for (var i = 0; i < controlElem.options.length; i++)
      if (controlElem.options[i].value == sNodeString)
        break;

    if (i < controlElem.options.length)
    {
      controlElem.selectedIndex = i;
      LocationChange(controlElem);
    }
  }
}

function include(url)  
{
  if ( document.all )
  {
    var xml = new ActiveXObject("Microsoft.XMLHTTP");
    xml.Open("GET", url, false);
    xml.Send(null)
    document.writeln(xml.responseText);
  }
  else  
  {
    var pageRequest = new XMLHttpRequest()
    pageRequest.open("GET", url, false);
    pageRequest.send(null);
    document.writeln(pageRequest.responseText);
  }
}        

