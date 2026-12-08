/* USER CODE BEGIN Header */
/**
  ******************************************************************************
  * @file           : main.c
  * @brief          : Main program body
  * @author			: Kobe Prior
  ******************************************************************************
  * @attention
  *
  * Copyright (c) 2026 STMicroelectronics.
  * All rights reserved.
  *
  * This software is licensed under terms that can be found in the LICENSE file
  * in the root directory of this software component.
  * If no LICENSE file comes with this software, it is provided AS-IS.
  *
  ******************************************************************************
  */
/* USER CODE END Header */
/* Includes ------------------------------------------------------------------*/
#include "main.h"

/* Private includes ----------------------------------------------------------*/
/* USER CODE BEGIN Includes */
/* Add extra headers here (e.g., <string.h> or peripheral helper headers). */
/* USER CODE END Includes */

/* Private typedef -----------------------------------------------------------*/
/* USER CODE BEGIN PTD */
/* Define custom structs, enums, or typedefs for protocol frames or LUTs here. */
/* USER CODE END PTD */

/* Private define ------------------------------------------------------------*/
/* USER CODE BEGIN PD */
/* Host-to-MCU UART command tags and device response bytes */
#define CMD_SET             0x01
#define CMD_LOAD_LUT        0x02
#define CMD_APPLY           0x03
#define RESP_ACK            0xAA
#define RESP_NACK           0xEE

/* Array and protocol sizing constants */
#define NUM_ELEMENTS        16
#define MAX_LUT             32     /* keep equal to MAX_LUT in helpers.py */
#define PAYLOAD_TIMEOUT_MS  50     /* Max wait time per UART payload chunk */
/* USER CODE END PD */

/* Private macro -------------------------------------------------------------*/
/* USER CODE BEGIN PM */
/* Add private function-like macros or bit-manipulation helpers here. */
/* USER CODE END PM */

/* Private variables ---------------------------------------------------------*/

SPI_HandleTypeDef hspi1;

UART_HandleTypeDef huart1;

/* USER CODE BEGIN PV */
/* Runtime buffers for immediate SET commands, LUT staging, and SPI words */
uint8_t  rx_buffer[NUM_ELEMENTS];                 /* SET payload */
uint8_t  lut_raw[MAX_LUT * NUM_ELEMENTS];         /* staging for an upload */
uint16_t spi_buf1[NUM_ELEMENTS];                  /* SET control words */
uint16_t lut_spi[MAX_LUT][NUM_ELEMENTS];          /* precomputed control words */
uint8_t  lut_n = 0;                               /* valid LUT entries */
/* USER CODE END PV */

/* Private function prototypes -----------------------------------------------*/
void SystemClock_Config(void);
static void SystemPower_Config(void);
static void MX_GPIO_Init(void);
static void MX_SPI1_Init(void);
static void MX_ICACHE_Init(void);
static void MX_USART1_UART_Init(void);
/* USER CODE BEGIN PFP */
/* Prototypes for phase conversion, SPI latch burst output, and UART framing */
void ProcessPhases(const uint8_t *raw, uint16_t *dst);
void RunSpiBurst(const uint16_t *words);
static void SendResp(uint8_t b);
static void UartRecover(void);
static void UartResync(void);
static HAL_StatusTypeDef RecvPayload(uint8_t *dst, uint16_t len, uint32_t timeout_ms);
static void DrainBytes(uint32_t count);
/* USER CODE END PFP */

/* Private user code ---------------------------------------------------------*/
/* USER CODE BEGIN 0 */
/* Pack each raw element phase byte into its 16-bit hardware control word */
void ProcessPhases(const uint8_t *raw, uint16_t *dst){
	for (int i = 0; i < NUM_ELEMENTS; i++){
		uint8_t phase = raw[i];
		/* bit packaging logic to form control word */
		dst[i] = ((i << 9) | ((phase & 0x40) << 2) | phase) << 3;
	}
}

/* Clock out all element words over SPI1 and latch each word on PA6 */
void RunSpiBurst(const uint16_t *words){
	for (int step = 0; step < NUM_ELEMENTS; step++){
		HAL_SPI_Transmit(&hspi1, (uint8_t *)&words[step], 1, 10);

		/* Pulse the latch AFTER EACH word is sent */
		__NOP();__NOP();__NOP();
		GPIOA->BSRR = GPIO_BSRR_BS6;
		__NOP(); __NOP(); __NOP(); __NOP(); __NOP(); __NOP();
		GPIOA->BSRR = GPIO_BSRR_BR6;
	}
}

/* Send a single status/response byte back to the host over USART1 */
static void SendResp(uint8_t b){
	HAL_UART_Transmit(&huart1, &b, 1, 10);
}

/* Clear UART error flags and reset HAL RX state after a fault or timeout */
static void UartRecover(void){
	__HAL_UART_CLEAR_OREFLAG(&huart1);
	__HAL_UART_CLEAR_FEFLAG(&huart1);
	__HAL_UART_CLEAR_NEFLAG(&huart1);
	huart1.ErrorCode = HAL_UART_ERROR_NONE;
	huart1.RxState = HAL_UART_STATE_READY;
}

/* Throw away bytes until the line has been quiet for 5 ms, so a partial
   frame can't be mistaken for new tags. */
static void UartResync(void){
	uint8_t b;
	UartRecover();
	while (HAL_UART_Receive(&huart1, &b, 1, 5) == HAL_OK) { }
	UartRecover();
}

/* Receive a fixed-length UART payload; resync the line if reception fails */
static HAL_StatusTypeDef RecvPayload(uint8_t *dst, uint16_t len, uint32_t timeout_ms){
	HAL_StatusTypeDef s = HAL_UART_Receive(&huart1, dst, len, timeout_ms);
	if (s != HAL_OK) UartResync();
	return s;
}

/* Discard an out-of-range payload in bounded chunks so the stream stays aligned */
static void DrainBytes(uint32_t count){
	uint8_t scratch[16];
	while (count){
		uint16_t chunk = (count > sizeof(scratch)) ? sizeof(scratch) : (uint16_t)count;
		if (HAL_UART_Receive(&huart1, scratch, chunk, PAYLOAD_TIMEOUT_MS) != HAL_OK){
			UartResync();
			return;
		}
		count -= chunk;
	}
}
/* USER CODE END 0 */

/**
  * @brief  The application entry point.
  * @retval int
  */
int main(void)
{

  /* USER CODE BEGIN 1 */
  /* Early local variable setup before HAL initialization */
  /* USER CODE END 1 */

  /* MCU Configuration--------------------------------------------------------*/

  /* Reset of all peripherals, Initializes the Flash interface and the Systick. */
  HAL_Init();

  /* USER CODE BEGIN Init */
  /* Custom post-HAL_Init setup before power and clock configuration */
  /* USER CODE END Init */

  /* Configure the System Power */
  SystemPower_Config();

  /* Configure the system clock */
  SystemClock_Config();

  /* USER CODE BEGIN SysInit */
  /* Custom setup after clock configuration and before peripheral init */
  /* USER CODE END SysInit */

  /* Initialize all configured peripherals */
  MX_GPIO_Init();
  MX_SPI1_Init();
  MX_ICACHE_Init();
  MX_USART1_UART_Init();
  /* USER CODE BEGIN 2 */
  /* One-time startup actions (e.g., default output states or startup banner) */
  /* USER CODE END 2 */

  /* Infinite loop */
  /* USER CODE BEGIN WHILE */
  /* Main UART command dispatcher loop */
  while (1)
  {
      uint8_t tag, arg;

      /* Wait for next command tag byte from host */
      if (HAL_UART_Receive(&huart1, &tag, 1, HAL_MAX_DELAY) != HAL_OK){
          UartRecover();
          continue;
      }

      switch (tag){
      case CMD_SET:
          /* Immediately convert and shift out one full element frame */
          if (RecvPayload(rx_buffer, NUM_ELEMENTS, PAYLOAD_TIMEOUT_MS) == HAL_OK){
              ProcessPhases(rx_buffer, spi_buf1);
              RunSpiBurst(spi_buf1);
              HAL_GPIO_TogglePin(GPIOC, GPIO_PIN_7);
              SendResp(RESP_ACK);
          }
          break;

      case CMD_LOAD_LUT: {
          /* Read LUT entry count, validate against MAX_LUT, and precompute SPI words */
          if (RecvPayload(&arg, 1, PAYLOAD_TIMEOUT_MS) != HAL_OK) break;
          uint16_t nbytes = (uint16_t)arg * NUM_ELEMENTS;
          if (arg == 0 || arg > MAX_LUT){
              DrainBytes(nbytes);
              SendResp(RESP_NACK);
              break;
          }
          if (RecvPayload(lut_raw, nbytes, 100 + 3 * arg) == HAL_OK){
              for (uint8_t k = 0; k < arg; k++){
                  ProcessPhases(&lut_raw[k * NUM_ELEMENTS], lut_spi[k]);
              }
              lut_n = arg;               /* commit only after a full, valid upload */
              SendResp(RESP_ACK);
          }
          break;
      }

      case CMD_APPLY:
          /* Apply a previously uploaded LUT index if within bounds */
          if (RecvPayload(&arg, 1, PAYLOAD_TIMEOUT_MS) != HAL_OK) break;
          if (arg < lut_n){
              RunSpiBurst(lut_spi[arg]);
              HAL_GPIO_TogglePin(GPIOC, GPIO_PIN_7);
              SendResp(RESP_ACK);
          } else {
              SendResp(RESP_NACK);
          }
          break;

      default:
          break;                          /* unknown tag: ignore, host will time out */
      }
  }
    /* USER CODE END WHILE */

    /* USER CODE BEGIN 3 */
  /* Unreachable unless the while(1) loop is exited */
  /* USER CODE END 3 */
}

/**
  * @brief System Clock Configuration
  * @retval None
  */
void SystemClock_Config(void)
{
  RCC_OscInitTypeDef RCC_OscInitStruct = {0};
  RCC_ClkInitTypeDef RCC_ClkInitStruct = {0};

  /** Configure the main internal regulator output voltage
  */
  if (HAL_PWREx_ControlVoltageScaling(PWR_REGULATOR_VOLTAGE_SCALE1) != HAL_OK)
  {
    Error_Handler();
  }

  /** Initializes the CPU, AHB and APB buses clocks
  */
  RCC_OscInitStruct.OscillatorType = RCC_OSCILLATORTYPE_MSI;
  RCC_OscInitStruct.MSIState = RCC_MSI_ON;
  RCC_OscInitStruct.MSICalibrationValue = RCC_MSICALIBRATION_DEFAULT;
  RCC_OscInitStruct.MSIClockRange = RCC_MSIRANGE_0;
  RCC_OscInitStruct.PLL.PLLState = RCC_PLL_ON;
  RCC_OscInitStruct.PLL.PLLSource = RCC_PLLSOURCE_MSI;
  RCC_OscInitStruct.PLL.PLLMBOOST = RCC_PLLMBOOST_DIV4;
  RCC_OscInitStruct.PLL.PLLM = 3;
  RCC_OscInitStruct.PLL.PLLN = 9;
  RCC_OscInitStruct.PLL.PLLP = 2;
  RCC_OscInitStruct.PLL.PLLQ = 2;
  RCC_OscInitStruct.PLL.PLLR = 1;
  RCC_OscInitStruct.PLL.PLLRGE = RCC_PLLVCIRANGE_1;
  RCC_OscInitStruct.PLL.PLLFRACN = 0;
  if (HAL_RCC_OscConfig(&RCC_OscInitStruct) != HAL_OK)
  {
    Error_Handler();
  }

  /** Initializes the CPU, AHB and APB buses clocks
  */
  RCC_ClkInitStruct.ClockType = RCC_CLOCKTYPE_HCLK|RCC_CLOCKTYPE_SYSCLK
                              |RCC_CLOCKTYPE_PCLK1|RCC_CLOCKTYPE_PCLK2
                              |RCC_CLOCKTYPE_PCLK3;
  RCC_ClkInitStruct.SYSCLKSource = RCC_SYSCLKSOURCE_PLLCLK;
  RCC_ClkInitStruct.AHBCLKDivider = RCC_SYSCLK_DIV1;
  RCC_ClkInitStruct.APB1CLKDivider = RCC_HCLK_DIV1;
  RCC_ClkInitStruct.APB2CLKDivider = RCC_HCLK_DIV1;
  RCC_ClkInitStruct.APB3CLKDivider = RCC_HCLK_DIV1;

  if (HAL_RCC_ClockConfig(&RCC_ClkInitStruct, FLASH_LATENCY_4) != HAL_OK)
  {
    Error_Handler();
  }
}

/**
  * @brief Power Configuration
  * @retval None
  */
static void SystemPower_Config(void)
{

  /*
   * Switch to SMPS regulator instead of LDO
   */
  if (HAL_PWREx_ConfigSupply(PWR_SMPS_SUPPLY) != HAL_OK)
  {
    Error_Handler();
  }
/* USER CODE BEGIN PWR */
/* Additional power-rail or low-power mode settings go here. */
/* USER CODE END PWR */
}

/**
  * @brief ICACHE Initialization Function
  * @param None
  * @retval None
  */
static void MX_ICACHE_Init(void)
{

  /* USER CODE BEGIN ICACHE_Init 0 */
  /* Local variables for custom ICACHE configuration */
  /* USER CODE END ICACHE_Init 0 */

  /* USER CODE BEGIN ICACHE_Init 1 */
  /* Pre-enable ICACHE adjustments */
  /* USER CODE END ICACHE_Init 1 */

  /** Enable instruction cache in 1-way (direct mapped cache)
  */
  if (HAL_ICACHE_ConfigAssociativityMode(ICACHE_1WAY) != HAL_OK)
  {
    Error_Handler();
  }
  if (HAL_ICACHE_Enable() != HAL_OK)
  {
    Error_Handler();
  }
  /* USER CODE BEGIN ICACHE_Init 2 */
  /* Post-enable ICACHE settings (e.g., memory regions) */
  /* USER CODE END ICACHE_Init 2 */

}

/**
  * @brief SPI1 Initialization Function
  * @param None
  * @retval None
  */
static void MX_SPI1_Init(void)
{

  /* USER CODE BEGIN SPI1_Init 0 */
  /* Local variables for custom SPI1 configuration */
  /* USER CODE END SPI1_Init 0 */

  SPI_AutonomousModeConfTypeDef HAL_SPI_AutonomousMode_Cfg_Struct = {0};

  /* USER CODE BEGIN SPI1_Init 1 */
  /* Pre-HAL_SPI_Init overrides for SPI1 */
  /* USER CODE END SPI1_Init 1 */
  /* SPI1 parameter configuration*/
  hspi1.Instance = SPI1;
  hspi1.Init.Mode = SPI_MODE_MASTER;
  hspi1.Init.Direction = SPI_DIRECTION_2LINES_TXONLY;
  hspi1.Init.DataSize = SPI_DATASIZE_16BIT;
  hspi1.Init.CLKPolarity = SPI_POLARITY_LOW;
  hspi1.Init.CLKPhase = SPI_PHASE_1EDGE;
  hspi1.Init.NSS = SPI_NSS_SOFT;
  hspi1.Init.BaudRatePrescaler = SPI_BAUDRATEPRESCALER_16;
  hspi1.Init.FirstBit = SPI_FIRSTBIT_LSB;
  hspi1.Init.TIMode = SPI_TIMODE_DISABLE;
  hspi1.Init.CRCCalculation = SPI_CRCCALCULATION_DISABLE;
  hspi1.Init.CRCPolynomial = 0x7;
  hspi1.Init.NSSPMode = SPI_NSS_PULSE_ENABLE;
  hspi1.Init.NSSPolarity = SPI_NSS_POLARITY_LOW;
  hspi1.Init.FifoThreshold = SPI_FIFO_THRESHOLD_01DATA;
  hspi1.Init.MasterSSIdleness = SPI_MASTER_SS_IDLENESS_00CYCLE;
  hspi1.Init.MasterInterDataIdleness = SPI_MASTER_INTERDATA_IDLENESS_00CYCLE;
  hspi1.Init.MasterReceiverAutoSusp = SPI_MASTER_RX_AUTOSUSP_DISABLE;
  hspi1.Init.MasterKeepIOState = SPI_MASTER_KEEP_IO_STATE_DISABLE;
  hspi1.Init.IOSwap = SPI_IO_SWAP_DISABLE;
  hspi1.Init.ReadyMasterManagement = SPI_RDY_MASTER_MANAGEMENT_INTERNALLY;
  hspi1.Init.ReadyPolarity = SPI_RDY_POLARITY_HIGH;
  if (HAL_SPI_Init(&hspi1) != HAL_OK)
  {
    Error_Handler();
  }
  HAL_SPI_AutonomousMode_Cfg_Struct.TriggerState = SPI_AUTO_MODE_DISABLE;
  HAL_SPI_AutonomousMode_Cfg_Struct.TriggerSelection = SPI_GRP1_GPDMA_CH0_TCF_TRG;
  HAL_SPI_AutonomousMode_Cfg_Struct.TriggerPolarity = SPI_TRIG_POLARITY_RISING;
  if (HAL_SPIEx_SetConfigAutonomousMode(&hspi1, &HAL_SPI_AutonomousMode_Cfg_Struct) != HAL_OK)
  {
    Error_Handler();
  }
  /* USER CODE BEGIN SPI1_Init 2 */
  /* Post-HAL_SPI_Init adjustments for SPI1 */
  /* USER CODE END SPI1_Init 2 */

}

/**
  * @brief USART1 Initialization Function
  * @param None
  * @retval None
  */
static void MX_USART1_UART_Init(void)
{

  /* USER CODE BEGIN USART1_Init 0 */
  /* Local variables for custom USART1 configuration */
  /* USER CODE END USART1_Init 0 */

  /* USER CODE BEGIN USART1_Init 1 */
  /* Pre-HAL_UART_Init overrides for USART1 */
  /* USER CODE END USART1_Init 1 */
  huart1.Instance = USART1;
  huart1.Init.BaudRate = 115200;
  huart1.Init.WordLength = UART_WORDLENGTH_8B;
  huart1.Init.StopBits = UART_STOPBITS_1;
  huart1.Init.Parity = UART_PARITY_NONE;
  huart1.Init.Mode = UART_MODE_TX_RX;
  huart1.Init.HwFlowCtl = UART_HWCONTROL_NONE;
  huart1.Init.OverSampling = UART_OVERSAMPLING_16;
  huart1.Init.OneBitSampling = UART_ONE_BIT_SAMPLE_DISABLE;
  huart1.Init.ClockPrescaler = UART_PRESCALER_DIV1;
  huart1.AdvancedInit.AdvFeatureInit = UART_ADVFEATURE_NO_INIT;
  if (HAL_UART_Init(&huart1) != HAL_OK)
  {
    Error_Handler();
  }
  if (HAL_UARTEx_SetTxFifoThreshold(&huart1, UART_TXFIFO_THRESHOLD_1_8) != HAL_OK)
  {
    Error_Handler();
  }
  if (HAL_UARTEx_SetRxFifoThreshold(&huart1, UART_RXFIFO_THRESHOLD_1_8) != HAL_OK)
  {
    Error_Handler();
  }
  if (HAL_UARTEx_DisableFifoMode(&huart1) != HAL_OK)
  {
    Error_Handler();
  }
  /* USER CODE BEGIN USART1_Init 2 */
  /* Post-HAL_UART_Init adjustments for USART1 */
  /* USER CODE END USART1_Init 2 */

}

/**
  * @brief GPIO Initialization Function
  * @param None
  * @retval None
  */
static void MX_GPIO_Init(void)
{
  GPIO_InitTypeDef GPIO_InitStruct = {0};
  /* USER CODE BEGIN MX_GPIO_Init_1 */
  /* Pre-GPIO initialization setup */
  /* USER CODE END MX_GPIO_Init_1 */

  /* GPIO Ports Clock Enable */
  __HAL_RCC_GPIOA_CLK_ENABLE();
  __HAL_RCC_GPIOC_CLK_ENABLE();

  /*Configure GPIO pin Output Level */
  HAL_GPIO_WritePin(GPIOA, GPIO_PIN_6, GPIO_PIN_RESET);

  /*Configure GPIO pin Output Level */
  HAL_GPIO_WritePin(GPIOC, GPIO_PIN_7, GPIO_PIN_RESET);

  /*Configure GPIO pin : PA6 */
  GPIO_InitStruct.Pin = GPIO_PIN_6;
  GPIO_InitStruct.Mode = GPIO_MODE_OUTPUT_PP;
  GPIO_InitStruct.Pull = GPIO_NOPULL;
  GPIO_InitStruct.Speed = GPIO_SPEED_FREQ_VERY_HIGH;
  HAL_GPIO_Init(GPIOA, &GPIO_InitStruct);

  /*Configure GPIO pin : PC7 */
  GPIO_InitStruct.Pin = GPIO_PIN_7;
  GPIO_InitStruct.Mode = GPIO_MODE_OUTPUT_PP;
  GPIO_InitStruct.Pull = GPIO_NOPULL;
  GPIO_InitStruct.Speed = GPIO_SPEED_FREQ_LOW;
  HAL_GPIO_Init(GPIOC, &GPIO_InitStruct);

  /* USER CODE BEGIN MX_GPIO_Init_2 */
  /* Post-GPIO initialization adjustments (e.g., extra pin configs) */
  /* USER CODE END MX_GPIO_Init_2 */
}

/* USER CODE BEGIN 4 */
/* Add additional helper functions or ISR callbacks here. */
/* USER CODE END 4 */

/**
  * @brief  This function is executed in case of error occurrence.
  * @retval None
  */
void Error_Handler(void)
{
  /* USER CODE BEGIN Error_Handler_Debug */
  /* User can add his own implementation to report the HAL error return state */
  __disable_irq();
  while (1)
  {
  }
  /* USER CODE END Error_Handler_Debug */
}
#ifdef USE_FULL_ASSERT
/**
  * @brief  Reports the name of the source file and the source line number
  *         where the assert_param error has occurred.
  * @param  file: pointer to the source file name
  * @param  line: assert_param error line source number
  * @retval None
  */
void assert_failed(uint8_t *file, uint32_t line)
{
  /* USER CODE BEGIN 6 */
  /* User can add his own implementation to report the file name and line number,
     ex: printf("Wrong parameters value: file %s on line %d\r\n", file, line) */
  /* USER CODE END 6 */
}
#endif /* USE_FULL_ASSERT */
