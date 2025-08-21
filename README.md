# LAGO Workshop – ARTI & MEIGA Simulation Environment

This repository contains the material used in the **LAGO Workshop**, focused on cosmic ray simulations with **ARTI** and detector response modeling with **MEIGA**.

---

### 📂 Repository Structure

- **arti.txt**  
  Step-by-step instructions for running ARTI simulations.

- **docker_install.txt**  
  Guide for installing Docker and setting up the containerized ARTI environment.

- **EAS3d.py**  
  Script to visualize air shower development in 3D.

- **EASsec.py**  
  Script to process secondary particles from ARTI outputs.

- **EAStime.py**  
  Script to analyze the time distribution of secondary particles.

- **999900.sec**  
  Example ARTI output file with secondary particles.

- **LAGO Workshop (3).pdf**  
  Slides used during the workshop.

---

### 🚀 Getting Started

#### 1. Install Docker
Follow the instructions in [`docker_install.txt`](docker_install.txt) to install Docker and configure your environment.

#### 2. Run ARTI in a container
Use the guide in [`arti.txt`](arti.txt) to:
- Pull the ARTI container.
- Mount a local folder for input/output.
- Run simulations of cosmic-ray showers.

#### 3. Process Simulation Data
The provided Python scripts allow you to analyze and visualize the ARTI outputs:

```bash
python3 EAS3d.py   # 3D visualization of showers
python3 EASsec.py  # Process secondary particle data
python3 EAStime.py # Analyze time distribution
python3 EASall.py  # 
```

# Pipeline ARTI

## 🚀 General Workflow with ARTI 

This is the recommended workflow to run and analyze simulations using **ARTI** inside Docker.

## 1. Run the container (first time only)
```bash
docker run -dit --name arti_container arti_image
```
Creates the container from the ARTI image.

## 2. Start the container (next times)
```bash
docker start arti_container
```

## 3. Access the container
```bash
docker exec -it arti_container bash
```

## 4. Run ARTI inside the container, /opt/arti/sims folder
- One primary simulations:
  ```bash
  ./rain.pl -r ../../corsika/run/ -v 78010 -h QGSIII -f fluka -s bga -m 1E5 -p 1 -q 0
  ```
- Full simulation batches:
  ```bash
  ./do_sims.sh -w ../../corsika/run/ -p pruebacampinas -v 78010 -h QGSIII -f fluka -u username -t 15 -s bga
  ```

## 5. For `do_sims`
- Go to the CORSIKA working directory.
- Run the generated `.sh` scripts:
  ```bash
  ./run_0001.sh
  ```

## 6. Extract data from CORSIKA binary outputs
Convert binary outputs to ROOT/ASCII or ARTI-compatible formats, depending on your configuration.

  ```bash
  for i in DAT??????.bz2; do j=$(echo $i | sed -e 's/.bz2//'); u=$(echo $j | sed -e 's/DAT//'); bzip2 -d -k $i; echo $j | ../../../arti/analysis/lagocrkread | ../../../arti/analysis/analysis -p -v $u; rm $j; done
  ```
## 7new step
  ```bash
bzcat *sec.bz2 | ../../../arti/analysis/showers -a 10 -d 10 -c 956. -n 1 1 -v salida
  ```

## 8. Decompress results 
```bash
bzip2 -d output_file
```


## for check the bin files

#!/bin/bash
```bash
for file in DAT*.lst.bz2; do
  echo -n "$file: "
  bzcat "$file" | tail -n 1
done
~    
```

# Pipeline MEIGA

## 1. Pull MEIGA
```bash
docker pull rmartinezmaple/meiga_lidera:1.0
```
## 2. run and mount it in a local folder
```bash
docker run -it --name meiga_name_of_container -v /local/path:/workspace --entrypoint bash rmartinezmaple/meiga_lidera:1.0
```
## 2. run and mount it in a local folder
```bash
docker run -it --name meiga_name_of_container -v /local/path:/workspace --entrypoint bash rmartinezmaple/meiga_lidera:1.0
```
## 3. go to /opt/meiga/build/Applications/G4WCDsimulator
```bash
./G4WCDSimulator -c G4WCDSimulator.json
```
## 4. decompress de output with gunzip
```bash
gunzip output.json.gz
```
 scrips of analysis /opt/meiga/src/Analysis copy in your local system for see the plots


