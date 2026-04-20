import os

path = "/Users/okano/Desktop/DEV/MotionSplat/SHARP/gaus3d.html"
with open(path, 'r') as f:
    content = f.read()

effects = ["StereoEffect", "AnaglyphEffect", "ParallaxBarrierEffect", "NoEffect"]

for effect in effects:
    # Find the start of the function
    start_str = f"function {effect}"
    start_pos = content.find(start_str)
    if start_pos == -1:
        continue
    
    # Find the end of this function (looking for the next '}' at the same indentation level is hard, 
    # so we'll look for the next major block or the end of the script)
    # A safer way: find where the function body ends. 
    # Since these functions are roughly the same structure (this.xxx = function),
    # we can find the last 'this.xxx = function' and then the next '}'
    
    # Let's find the closing brace of the function. 
    # In this file, the effects are followed by another function or the export.
    search_pos = start_pos
    last_brace_pos = -1
    
    # Scan forward to find the matching closing brace (simple counter)
    brace_count = 0
    found_first_open = False
    for i in range(start_pos, len(content)):
        if content[i] == '{':
            brace_count += 1
            found_first_open = True
        elif content[i] == '}':
            brace_count -= 1
            if found_first_open and brace_count == 0:
                last_brace_pos = i
                break
    
    if last_brace_pos != -1:
        class_body = content[start_pos:last_brace_pos]
        
        injection = ""
        if "this.end =" not in class_body:
            injection += "        this.end = function() {};\n"
        if "this.dispose =" not in class_body:
            injection += "        this.dispose = function() {};\n"
            
        if injection:
            content = content[:last_brace_pos] + "    " + injection + content[last_brace_pos:]

with open(path, 'w') as f:
    f.write(content)

print("Effect classes updated with missing methods.")
