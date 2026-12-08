# Phase Controller Firmware

The STM32 project lives in `Firmware/Phase_Controller`. It appears in the IDE as **Phase_Shifter**.

## 1. Install the tools

You need both. STM32CubeIDE 2.0 and newer no longer include STM32CubeMX.

**STM32CubeIDE** (edit, build, upload)

1. Download the installer for your operating system from <https://www.st.com/en/development-tools/stm32cubeide.html>. ST may ask you to sign in or give an email address.
2. Run the installer and accept the default options, including the ST-LINK drivers if offered.

**STM32CubeMX** (pin and peripheral configuration)

1. Download it from <https://www.st.com/en/development-tools/stm32cubemx.html>. Get **STM32CubeMX**, not STM32CubeMX2, which does not use `.ioc` files.
2. Run the installer and accept the default options.

On a Mac, choose the download that matches your processor (Apple silicon or Intel).

## 2. Get the code

Clone this repository with Git.

## 3. Import the project

1. Open STM32CubeIDE and pick any workspace folder **outside the repository**.
2. Go to **File → Import... → General → Existing Projects into Workspace → Next**.
3. Next to **Select root directory**, click **Browse** and choose `Firmware/Phase_Controller`.
4. Check that **Phase_Shifter** is selected.
5. **Leave "Copy projects into workspace" unchecked**, so your edits stay in the repository.
6. Click **Finish**.

## 4. Upload the code to the board

1. Plug the microcontroller board into your computer with a USB data cable. If the board has no built-in ST-LINK, connect it through an external ST-LINK programmer.
2. Select **Phase_Shifter** in the Project Explorer.
3. Click the green **Run** (play) button. This builds the project and uploads it.
4. If a launch configuration window appears the first time, choose **STM32 C/C++ Application** if asked, keep the defaults, and click **OK**.

## Changing the hardware configuration

1. Open the `.ioc` file in `Firmware/Phase_Controller` with STM32CubeMX.
2. Make your changes and click **Generate Code**.
3. In STM32CubeIDE, right-click the project, choose **Refresh**, then run it.

Keep your own code between the `USER CODE BEGIN` and `USER CODE END` comments, or code generation may overwrite it. If CubeMX asks to migrate the `.ioc` to a newer version, check with the team before committing that change.
